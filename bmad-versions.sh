#!/usr/bin/env bash
# bmad-versions.sh — fetch the LATEST published versions of bmad-loop and BMAD Method.
#
# WHY IT IS A SEPARATE PROGRAM. The status line redraws every few seconds; asking the
# network how a project is doing takes a second or two. Doing that inline would freeze
# the prompt, so this runs DETACHED, on its own slow clock, and writes one small file
# that the status line reads for free:
#
#     ~/.claude/bmad-versions        stamp=… loop_latest=… method_latest=… method_next=…
#                                    loop_releases=… method_releases=…  (comma lists)
#
# The status line never calls the network and never waits for this. When the file is
# missing or old it simply shows nothing about updates — which is the behaviour every
# other block here already has: hide, never guess.
#
# WHAT IT DOES NOT DO: it does not read the INSTALLED versions, and that is deliberate.
# Those are local and free to read, so the status line reads them itself at draw time —
# meaning the notice disappears the instant an upgrade lands, instead of lingering until
# the next fetch. The one exception is bmad-loop's installed version, recorded here as a
# fallback for installs this file cannot see (see the status line's own comment).
#
# THE TWO CHANNELS ARE NOT THE SAME KIND OF THING:
#
#   bmad-loop     is a git project. Ema runs a FORK, so "the latest" is upstream's newest
#                 release tag (bmad-code-org/bmad-loop), not his fork's.
#   BMAD Method   is an npm package with TWO channels that both matter: `latest` and
#                 `next`. Some of his projects deliberately track `next` (measured
#                 2026-09-05: gritty and Live-the-Dungeon on 6.10.1-next.12), so a
#                 project on a prerelease must be compared against `next` — comparing it
#                 against `latest` would nag it toward a version that is not its channel.
#
# Usage: bmad-versions.sh [--print] [--self-test]
#   (no flag)   fetch and write the file; silent
#   --print     fetch, write, and echo what was written
# Exit: 0 wrote something usable, 2 nothing usable was obtained.

set -uo pipefail
export LC_ALL=C

OUT="${BMAD_VERSIONS_OUT:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/bmad-versions}"
UPSTREAM="${BMAD_LOOP_UPSTREAM:-bmad-code-org/bmad-loop}"
NPM_PKG="${BMAD_METHOD_PKG:-bmad-method}"
NET_TIMEOUT="${BMAD_VERSIONS_TIMEOUT:-20}"
PRINT=0

for a in "$@"; do
    case "$a" in
        --print) PRINT=1 ;;
        --self-test) SELFTEST=1 ;;
        -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    esac
done

# A version comes out of someone else's program, so it is INPUT: anything that is not a
# version is dropped rather than written into a file the status line will render.
tag_to_version() {
    local v=${1#v}
    case "$v" in
        ''|*[!0-9.a-zA-Z_-]*) printf '' ;;
        [0-9]*) printf '%s' "$v" ;;
        *) printf '' ;;
    esac
}

# A list of published versions, one per line on stdin -> the FINAL releases only, comma
# separated, each one filtered like any other version. Prereleases are left out on purpose:
# the status line counts how many releases a project is behind, and bmad-method has
# published about three prereleases for every release (525 versions, 128 final, measured
# 2026-12-04) - counted, they would turn "3 behind" into "40 behind" and say nothing.
releases_list() {
    local v out=""
    while IFS= read -r v; do
        v=$(tag_to_version "$v")
        case "$v" in ''|*-*) continue ;; esac
        out="${out:+$out,}$v"
    done
    printf '%s' "$out"
}

# --------------------------------------------------------------------- the self-test
# It does NOT touch the network: a test that needs the internet fails for reasons that
# have nothing to do with the code, and then gets switched off. What is proved here is
# the part that has actually been wrong: reading a version out of someone else's output.
if [ "${SELFTEST:-0}" = 1 ]; then
    RUN=0; FAIL=0
    ck() { RUN=$((RUN+1)); if [ "$3" = "$2" ]; then printf '  ok    %-24s %s\n' "$1" "$3"
           else FAIL=$((FAIL+1)); printf '  FAIL  %-24s atteso=%s ottenuto=%s\n' "$1" "$2" "$3"; fi; }
    # tag_to_version strips a leading v and refuses anything that is not a version
    ck "tag-con-v"      "0.11.1" "$(tag_to_version v0.11.1)"
    ck "tag-senza-v"    "0.11.1" "$(tag_to_version 0.11.1)"
    # 🔴 THIS CASE FIRST, and it is not ceremony. The two negative cases below expect an
    # EMPTY answer, which is exactly what a MISSING function also produces: when the
    # definition sat below this block they both reported `ok` while nothing was being
    # tested at all. Measured 2026-09-05, on this file. So the suite proves the function
    # exists before it trusts a single empty answer.
    ck "la-funzione-esiste" "si" "$(type -t tag_to_version >/dev/null 2>&1 && echo si || echo NO)"
    ck "tag-spazzatura" ""       "$(tag_to_version 'main; rm -rf /')"
    ck "tag-vuoto"      ""       "$(tag_to_version '')"
    ck "npm-prerelease" "6.11.1-next.44" "$(tag_to_version 6.11.1-next.44)"
    ck "lista-esiste"   "si" "$(type -t releases_list >/dev/null 2>&1 && echo si || echo NO)"
    ck "lista-rilasci"  "7.0.0,7.1.0" "$(printf 'v7.0.0\n7.1.0-next.2\n\n7.1.0\nx;y\n' | releases_list)"
    ck "lista-intatta"  "7.0.0,7.1.0,7.2.0" "$(printf '%s\n' 7.0.0,7.1.0,7.2.0 | tr ',' '\n' | releases_list)"
    printf 'casi=%d falliti=%d\n' "$RUN" "$FAIL"
    [ "$FAIL" = 0 ] || exit 1
    exit 0
fi

# 🔴 AN ATOMIC LEASE, TAKEN BY THE FETCHER ITSELF. The status line rate-limits its spawns
# with a timestamp file, which is a rate limiter and not a lock: several terminals reading
# the same old stamp in the same second all spawn. That alone is harmless — the writes are
# atomic — but a HUNG fetcher is not waited on, so a long network outage quietly stacks up
# detached `gh` and `npm` processes. `mkdir` is the one filesystem operation that is atomic
# everywhere: exactly one caller creates it, the rest exit immediately having done nothing.
# A lease older than ten minutes belonged to something that died and is taken over.
LEASE="${OUT}.lease"
if ! mkdir "$LEASE" 2>/dev/null; then
    _lts=0
    [ -r "$LEASE/ts" ] && read -r _lts < "$LEASE/ts" 2>/dev/null
    case "$_lts" in ''|*[!0-9]*) _lts=0 ;; esac
    if [ $(( $(date +%s) - _lts )) -lt 600 ]; then
        exit 0                      # somebody else is already asking; not an error
    fi
    rm -rf "$LEASE" 2>/dev/null
    mkdir "$LEASE" 2>/dev/null || exit 0
fi
printf '%s\n' "$(date +%s)" > "$LEASE/ts" 2>/dev/null
trap 'rm -rf "$LEASE" 2>/dev/null' EXIT INT TERM

# EVERY network call gets a deadline. curl had one from the start; `gh` and `npm` did not,
# and an uncapped call is exactly how a detached process becomes a permanent one. `timeout`
# is not on macOS by default, so the cap is applied with whatever exists and the call is
# simply made without one where nothing does — the lease above still bounds the damage.
CAP=""
if command -v timeout >/dev/null 2>&1; then CAP="timeout $NET_TIMEOUT"
elif command -v gtimeout >/dev/null 2>&1; then CAP="gtimeout $NET_TIMEOUT"; fi

loop_latest=""; method_latest=""; method_next=""; loop_installed=""
loop_releases=""; method_releases=""


# --- bmad-loop: upstream's newest RELEASE tag ---------------------------------------
# `gh` first because it carries the user's own credentials and is not rate-limited into
# uselessness; plain curl as the fallback, so a machine without `gh` still gets the
# number. Neither is required: with both missing the block simply never mentions the loop.
if command -v gh >/dev/null 2>&1; then
    loop_latest=$(tag_to_version "$($CAP gh api "repos/$UPSTREAM/releases/latest" --jq .tag_name 2>/dev/null)")
fi
if [ -z "$loop_latest" ] && command -v curl >/dev/null 2>&1; then
    loop_latest=$(tag_to_version "$(curl -fsSL --max-time "$NET_TIMEOUT" \
        "https://api.github.com/repos/$UPSTREAM/releases/latest" 2>/dev/null \
        | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)")
fi
# Every published release, so the status line can say how many an install is behind.
# Drafts and releases marked as prereleases are skipped; a hundred is more than the
# project has ever published (29 final releases on 2026-12-04).
if command -v gh >/dev/null 2>&1; then
    loop_releases=$($CAP gh api "repos/$UPSTREAM/releases?per_page=100" \
        --jq '.[] | select(.draft | not) | select(.prerelease | not) | .tag_name' 2>/dev/null | releases_list)
fi
# The curl fallback reads the same flags through jq (which the installer requires): a
# release GitHub marks as a prerelease has no hyphen in its tag more often than not.
if [ -z "$loop_releases" ] && command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    loop_releases=$(curl -fsSL --max-time "$NET_TIMEOUT" \
        "https://api.github.com/repos/$UPSTREAM/releases?per_page=100" 2>/dev/null \
        | jq -r '.[] | select(.draft | not) | select(.prerelease | not) | .tag_name' 2>/dev/null | releases_list)
fi

# --- BMAD Method: both npm channels --------------------------------------------------
if command -v npm >/dev/null 2>&1; then
    _tags=$($CAP npm view "$NPM_PKG" dist-tags --json 2>/dev/null)
    method_latest=$(tag_to_version "$(printf '%s' "$_tags" | sed -n 's/.*"latest"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)")
    method_next=$(tag_to_version   "$(printf '%s' "$_tags" | sed -n 's/.*"next"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'   | head -n1)")
    method_releases=$($CAP npm view "$NPM_PKG" versions --json 2>/dev/null \
        | tr -d '[]" \r' | tr ',' '\n' | releases_list)
fi

# --- the fallback reading of the INSTALLED loop --------------------------------------
if command -v bmad-loop >/dev/null 2>&1; then
    loop_installed=$(tag_to_version "$(bmad-loop --version 2>/dev/null | awk '{print $NF}')")
fi

# 🔴 A CHANNEL THAT DID NOT ANSWER KEEPS THE VALUE IT HAD, and the first version of this
# did the opposite: with GitHub down and npm up it wrote an EMPTY `loop_latest` next to a
# brand new stamp, so a real bmad-loop update stayed hidden for the six hours until the
# cache aged out — and the status line had no way to tell "there is nothing newer" from
# "nobody could ask". Each field falls back to what is already on disk, individually.
if [ -r "$OUT" ]; then
    _p_loop=""; _p_m_latest=""; _p_m_next=""; _p_loop_rel=""; _p_m_rel=""
    while IFS='=' read -r _k _v; do
        case "$_k" in
            loop_latest)   _p_loop=$_v ;;
            method_latest) _p_m_latest=$_v ;;
            method_next)   _p_m_next=$_v ;;
            loop_releases)   _p_loop_rel=$_v ;;
            method_releases) _p_m_rel=$_v ;;
        esac
    done < "$OUT"
    [ -z "$loop_latest" ]   && loop_latest=$(tag_to_version "$_p_loop")
    [ -z "$method_latest" ] && method_latest=$(tag_to_version "$_p_m_latest")
    [ -z "$method_next" ]   && method_next=$(tag_to_version "$_p_m_next")
    # The trailing newline is not decoration: `read` drops a last line that has none, and
    # without it every failed fetch cost the cached list its newest release.
    [ -z "$loop_releases" ]   && loop_releases=$(printf '%s\n' "$_p_loop_rel" | tr ',' '\n' | releases_list)
    [ -z "$method_releases" ] && method_releases=$(printf '%s\n' "$_p_m_rel" | tr ',' '\n' | releases_list)
fi

if [ -z "$loop_latest" ] && [ -z "$method_latest" ] && [ -z "$method_next" ]; then
    exit 2      # nothing usable: leave whatever is on disk, an old file beats a blank one
fi

# Atomic: a reader must never see this half-written.
_dir=${OUT%/*}
[ -d "$_dir" ] || mkdir -p "$_dir" 2>/dev/null
{
    printf 'stamp=%s\n'          "$(date +%s)"
    printf 'loop_latest=%s\n'    "$loop_latest"
    printf 'loop_installed=%s\n' "$loop_installed"
    printf 'method_latest=%s\n'  "$method_latest"
    printf 'method_next=%s\n'    "$method_next"
    printf 'loop_releases=%s\n'   "$loop_releases"
    printf 'method_releases=%s\n' "$method_releases"
} > "$OUT.tmp.$$" 2>/dev/null && mv -f "$OUT.tmp.$$" "$OUT" 2>/dev/null

[ "$PRINT" = 1 ] && cat "$OUT"
exit 0
