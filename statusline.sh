#!/bin/bash
# —pacekeeper—> · a status line for Claude Code
# What can show up on it:
#   - the model in use
#   - directory : session name (when it has been renamed)
#   - branch in green (RGB) when clean, orange when there are changes
#   - up-arrow n for unpushed commits, down-arrow n for commits to pull
#   - * for local modifications, + for untracked files
#   - a context bar with its percentage (from the JSON)
#   - progress of the plan in flight (gear, tasks done/total, current piece). It hides
#     itself 10 minutes after the plan is complete (CC_PLAN_DONE_FADE_MIN, 0 = never), and
#     can be limited to certain folders by writing `**Scope:** /path` in the preamble of
#     the register. The register may be called PIANO.md or PLAN.md and be written in
#     Italian or English: names, labels and states are recognised in both languages, with
#     or without backticks and bold. Details in the comment above that block.
#   - bmad-loop / BMAD Method updates, ONLY when one is available, with the new version
#     in brackets. Never fetched on the drawing path: see the block's own comment.
#   - session cost (API users only, above $0.01)
#   - `auto: presente · max` / `auto: assente · bassa`, ONLY on the line of the session that is the main of a
#     live autonomous session (/auto). Details and the self-test in the block just below.

# --- Autonomous mode: is THIS session the main of a live /auto session, and is Ema here? ---
# Ema, 2026-09-13 21:22: «io in questo momento non ho presente se questa specifica sessione
# sia governata dalla modalità automatica o meno … vorrei che appaia nella status line anche
# l'indicatore che dice modalità auto attiva ed anche con la sottomodalità, cioè se io gli ho
# detto presente o assente».
#
# WHAT DECIDES "auto". `auto-init.sh:58` writes the driving session's id into
# <dir>/MAIN_SESSION_ID for every auto session it creates under ~/.claude/auto-sessions/, and
# the status line JSON carries `session_id` (2.1.270 binary: `session_id:e.id,
# transcript_path:yf(e.id)` — the transcript is NAMED after the id, which is why the other
# blocks here derive the id from the transcript's basename; that stays the fallback). So:
# this session is auto when its id is the content of some <dir>/MAIN_SESSION_ID whose
# <dir>/QUEUE.md exists. The NEWEST such dir decides (names are timestamps, so the glob's
# order is the clock). A session whose Claude process has ended never draws a status line,
# so a stale marker of a dead session cannot light this up; the one residual case is the same
# process outliving its auto session with no closing marker written — see CLOSED below.
# NOTE the one place this can disagree with the gate: guard-pace-gate.sh:233-236 reads ONLY
# <CURRENT>/MAIN_SESSION_ID, this block reads every dir. With one auto session alive they
# say the same thing; with two (measured 2026-09-13 22:30: CURRENT → 20260913-1724 while
# the session driving 20260913-1156 was still working) each of the two mains reads `auto`
# here, and the gate treats only the CURRENT one as such. Ema was already asked which is
# the main (20260913-1724/QUEUE.md, «Cosa aspetta Ema»); the line reports the files as
# they are and does not pick a side.
#
# CLOSED. There is NO marker that the auto scripts write when a session ends (measured
# 2026-09-13: `grep -rn CLOSED- skills/auto hooks` finds nothing that writes one). What exists
# on disk is hand-written: <dir>/STOP.md (20260902-2139), <dir>/ANNULLATA.md (20260814-0224),
# and a top-level CLOSED-<dir> file (CLOSED-20260823-2106). Those three shapes, plus <dir>/CLOSED
# for whoever writes one next, are what "closed" means here. `QUEUE-EMPTY` in ALERTS.md is NOT
# closed: it is the watcher's natural end, and 7 of 7 sessions that reached it kept writing
# QUEUE.md afterwards (up to 24 h later).
#
# PRESENCE. The same rule as guard-pace-gate.sh:109-111: one `read -r` of
# ~/.claude/triade/PRESENZA; the exact word `presente` is present, anything else — missing
# file, empty, `forse`, a trailing CR — is `assente`. Identical code, identical verdict.
#
# COST. The line is redrawn every 8 s: this is one glob over ~60 directories, `[ -f ]` tests and
# `read` builtins — no fork. Measured 2026-09-13: 52 candidate dirs, 0.027 s including bash's
# own start-up. Nothing is cached, because the thing that changes (PRESENZA) changes by his hand.
#
# Overrides, for the self-test only: PACEKEEPER_AUTO_SESSIONS_DIR, PACEKEEPER_PRESENZA_FILE.
# Off switch: DISABLE=auto in subscription.conf, like every other block.
#
# falsifier: write this session's id into a fresh <dir>/MAIN_SESSION_ID with a QUEUE.md and
# the segment does not appear within 8 s; or `auto-init.sh` grows a closing marker with a name
# not listed above and a closed session keeps showing `auto: …`.
pk_auto_label() {
    local sid=$1
    local base="${PACEKEEPER_AUTO_SESSIONS_DIR:-$HOME/.claude/auto-sessions}"
    local pres="${PACEKEEPER_PRESENZA_FILE:-$HOME/.claude/triade/PRESENZA}"
    local d hit="" m p
    [ -n "$sid" ] || return 0
    [ -d "$base" ] || return 0
    for d in "$base"/*/; do
        d=${d%/}
        [ -f "$d/MAIN_SESSION_ID" ] && [ -f "$d/QUEUE.md" ] || continue
        m=""
        read -r m < "$d/MAIN_SESSION_ID" 2>/dev/null
        [ "$m" = "$sid" ] && hit=$d
    done
    [ -n "$hit" ] || return 0
    # the newest matching dir decides, and a closed one closes the question
    [ -e "$hit/STOP.md" ] && return 0
    [ -e "$hit/ANNULLATA.md" ] && return 0
    [ -e "$hit/CLOSED" ] && return 0
    [ -e "$base/CLOSED-${hit##*/}" ] && return 0
    # LEVEL. Read the way auto-pace.sh reads it (its line ~1004): the FIRST `INTENSITY:` line of
    # QUEUE.md, the first **bolded** word on it. `DISATTIVATA` is what «interrompi modalità auto»
    # writes there: the session is over, so it closes the question like STOP.md does. A level
    # the governor wrote is marked `(governato` on the same line and gets a `gov` suffix.
    local line lv="" gov=""
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            INTENSITY:*)
                [[ "$line" =~ \*\*([A-Za-z]+)\*\* ]] && lv=${BASH_REMATCH[1]}
                case "$line" in *"(governato"*|*"(Governato"*) gov=1 ;; esac
                break ;;
        esac
    done 2>/dev/null < "$hit/QUEUE.md"   # a queue gone or unreadable since the test above: silent
    case "$lv" in [Dd][Ii][Ss][Aa][Tt][Tt][Ii][Vv][Aa][Tt][Aa]) return 0 ;; esac
    [ -n "$lv" ] && [ -n "$gov" ] && lv="$lv gov"
    # Output: `presente` or `assente` (the key, not the translation), then the level if any.
    p=""
    [ -r "$pres" ] && read -r p < "$pres" 2>/dev/null
    case "$p" in
        presente) printf 'presente' ;;
        *)        printf 'assente' ;;
    esac
    [ -n "$lv" ] && printf ' %s' "$lv"
    return 0
}

# `statusline.sh --self-test-auto`: the block above against a throwaway tree, never the real
# files. Prints one line per case and `casi=N passati=N falliti=N`; exit 1 when any failed.
# It runs BEFORE stdin is read, so it can be called from a terminal with nothing piped in.
if [ "${1:-}" = "--self-test-auto" ]; then
    _st_tmp=$(mktemp -d "${TMPDIR:-/tmp}/pk-auto-selftest.XXXXXX") || exit 2
    _st_base="$_st_tmp/auto-sessions"; _st_pres="$_st_tmp/PRESENZA"
    _st_n=0; _st_ok=0; _st_ko=0
    _st_mk() {  # <dir-name> <session-id> [extra file names...]
        local d="$_st_base/$1"; shift; local sid=$1; shift
        mkdir -p "$d/reports"; printf '%s\n' "$sid" > "$d/MAIN_SESSION_ID"; : > "$d/QUEUE.md"
        local f; for f in "$@"; do : > "$d/$f"; done
    }
    _st_case() {  # <name> <expected> <session-id> [auto-sessions dir, default the fake one]
        local got
        got=$(PACEKEEPER_AUTO_SESSIONS_DIR="${4:-$_st_base}" PACEKEEPER_PRESENZA_FILE="$_st_pres" pk_auto_label "$3")
        _st_n=$(( _st_n + 1 ))
        if [ "$got" = "$2" ]; then
            _st_ok=$(( _st_ok + 1 )); printf '  ok   %-44s -> %s\n' "$1" "${got:-<vuoto>}"
        else
            _st_ko=$(( _st_ko + 1 )); printf '\033[31m  KO   %-44s -> atteso %s, ottenuto %s\033[0m\n' "$1" "${2:-<vuoto>}" "${got:-<vuoto>}"
        fi
    }
    mkdir -p "$_st_base"
    _st_mk 20260101-0100 sid-a
    printf 'presente\n' > "$_st_pres"
    _st_case "a: id nella dir, PRESENZA=presente"            "presente"      sid-a
    rm -f "$_st_pres"
    _st_case "b: stesso id, PRESENZA mancante"               "assente"       sid-a
    printf 'assente\n' > "$_st_pres"
    _st_case "b2: PRESENZA=assente"                          "assente"       sid-a
    printf '  presente  \n' > "$_st_pres"
    _st_case "b3: PRESENZA=presente con spazi intorno"       "presente"      sid-a
    printf 'forse\n' > "$_st_pres"
    _st_case "b4: PRESENZA=forse"                            "assente"       sid-a
    printf 'presente\n' > "$_st_pres"
    _st_case "c: id assente da ogni dir"                     ""              sid-nope
    _st_case "c2: id vuoto"                                  ""              ""
    _st_mk 20260101-0200 sid-d STOP.md
    _st_case "d: dir chiusa da STOP.md"                      ""              sid-d
    _st_mk 20260101-0210 sid-d2 ANNULLATA.md
    _st_case "d2: dir chiusa da ANNULLATA.md"                ""              sid-d2
    _st_mk 20260101-0220 sid-d3 CLOSED
    _st_case "d3: dir chiusa da CLOSED"                      ""              sid-d3
    _st_mk 20260101-0230 sid-d4; : > "$_st_base/CLOSED-20260101-0230"
    _st_case "d4: dir chiusa da CLOSED-<dir> al livello sopra" ""            sid-d4
    mkdir -p "$_st_base/20260101-0300"; printf 'sid-e\n' > "$_st_base/20260101-0300/MAIN_SESSION_ID"
    _st_case "e: MAIN_SESSION_ID senza QUEUE.md"             ""              sid-e
    _st_mk 20260101-0400 sid-f; _st_mk 20260101-0500 sid-f STOP.md
    _st_case "f: due dir, la più nuova chiusa -> vince lei"  ""              sid-f
    _st_mk 20260101-0600 sid-g STOP.md; _st_mk 20260101-0700 sid-g
    _st_case "f2: due dir, la più nuova aperta -> vince lei" "presente"      sid-g
    _st_case "h: cartella auto-sessions inesistente"         ""              sid-a "$_st_tmp/non-esiste"
    # the level, from the first INTENSITY line of QUEUE.md
    printf 'presente\n' > "$_st_pres"
    _st_mk 20260102-0100 sid-l1; printf '# Coda\n\nINTENSITY: **max** (Ema «/auto max presente»)\n' > "$_st_base/20260102-0100/QUEUE.md"
    _st_case "l1: INTENSITY **max** alla riga 3"            "presente max"       sid-l1
    _st_mk 20260102-0200 sid-l2; printf 'INTENSITY: **staffetta** (fino alle 8, poi **max**)\nINTENSITY: **bassa**\n' > "$_st_base/20260102-0200/QUEUE.md"
    _st_case "l2: due INTENSITY, vince la prima, prima parola" "presente staffetta" sid-l2
    _st_mk 20260102-0300 sid-l3; printf 'INTENSITY: **alta** (governato; SCENDI da max)\n' > "$_st_base/20260102-0300/QUEUE.md"
    _st_case "l3: livello scritto dal governatore"          "presente alta gov"  sid-l3
    _st_mk 20260102-0400 sid-l4; printf 'INTENSITY: **DISATTIVATA** (Ema «interrompi»)\n' > "$_st_base/20260102-0400/QUEUE.md"
    _st_case "l4: DISATTIVATA chiude la sessione"           ""                   sid-l4
    _st_mk 20260102-0500 sid-l5; printf 'INTENSITY: **media**' > "$_st_base/20260102-0500/QUEUE.md"
    _st_case "l5: riga senza a capo finale"                 "presente media"     sid-l5
    _st_mk 20260102-0600 sid-l6; printf 'INTENSITY: alta, senza grassetto\n' > "$_st_base/20260102-0600/QUEUE.md"
    _st_case "l6: INTENSITY senza parola in grassetto"      "presente"           sid-l6
    rm -f "$_st_pres"
    _st_case "l7: livello con PRESENZA mancante"            "assente max"        sid-l1
    _st_mk 20260102-0700 sid-l8; chmod 000 "$_st_base/20260102-0700/QUEUE.md"
    _st_errs=$(PACEKEEPER_AUTO_SESSIONS_DIR="$_st_base" PACEKEEPER_PRESENZA_FILE="$_st_pres" pk_auto_label sid-l8 2>&1 >/dev/null)
    _st_case "l8: QUEUE.md illeggibile, stderr vuoto"       ""                   "" ; [ -z "$_st_errs" ] || { _st_ok=$(( _st_ok - 1 )); _st_ko=$(( _st_ko + 1 )); printf '\033[31m  KO   l8 stderr: %s\033[0m\n' "$_st_errs"; }
    chmod 644 "$_st_base/20260102-0700/QUEUE.md"
    rm -rf "$_st_tmp"
    printf 'casi=%s passati=%s falliti=%s\n' "$_st_n" "$_st_ok" "$_st_ko"
    [ "$_st_ko" -eq 0 ] && exit 0 || exit 1
fi

input=$(cat)

# Every field needed in ONE single call to jq (this used to be 10 separate processes):
# the script is re-run constantly, so every fork is paid for.
# One field per line, read with separate reads: do NOT use @tsv + IFS=tab, because bash
# treats a tab as whitespace and collapses consecutive separators, sliding the values
# left when a field in the middle is empty (an API user with no rate_limits, say).
{
    read -r cwd
    read -r model
    read -r transcript_path
    read -r ctx_pct
    read -r five_pct
    read -r week_pct
    read -r five_reset
    read -r week_reset
    read -r effort_level
    read -r session_id
    read -r ctx_tokens
    read -r ctx_model_win
} <<EOF
$(echo "$input" | jq -r '
    (.workspace.current_dir // ""),
    (.model.display_name // ""),
    (.transcript_path // ""),
    (.context_window.used_percentage // 0),
    (.rate_limits.five_hour.used_percentage // .rate_limits.fiveHour.usedPercentage // .rateLimits.fiveHour.usedPercentage // ""),
    (.rate_limits.seven_day.used_percentage // .rate_limits.sevenDay.usedPercentage // .rateLimits.sevenDay.usedPercentage // ""),
    (.rate_limits.five_hour.resets_at // .rate_limits.fiveHour.resetsAt // .rateLimits.fiveHour.resetsAt // ""),
    (.rate_limits.seven_day.resets_at // .rate_limits.sevenDay.resetsAt // .rateLimits.sevenDay.resetsAt // ""),
    (.effort.level // ""),
    (.session_id // ""),
    (.context_window.total_input_tokens // ""),
    (.context_window.context_window_size // "")
' 2>/dev/null)
EOF

[ -z "$cwd" ] && cwd="$PWD"
[ -z "$ctx_pct" ] && ctx_pct=0

# THE JSON IS INPUT, NOT A PROMISE. These values end up inside `$(( ))` and inside awk.
# A field that is not a plain number turns arithmetic into an error printed on the line:
# `"resets_at": "1/0"` produces a division-by-zero message. Anything that is not a bare
# integer, or a bare decimal for the percentages, is dropped - and a dropped field simply
# hides its block, which is the behaviour every other failure here already has.
# `0[0-9]*` is rejected too: shell arithmetic reads a leading zero as octal, so "08"
# produces "value too great for base" printed on the status line. And a lone "." passes
# a naive digits-or-dot test while being no number at all.
# Extended patterns, for the one substitution that strips colour escapes when measuring
# how wide a block is on screen. It only ADDS syntax; every plain glob in here keeps
# meaning what it meant.
shopt -s extglob

pk_int()  { case "$1" in ''|*[!0-9]*|0?*) return 1 ;; *) return 0 ;; esac; }
pk_pct()  {
    # `0?*` was meant to catch a leading zero like "08", but it also matches "0.5" - so
    # every percentage below one was thrown away and its whole block vanished from the
    # line. Found on the fourth review, and my own tests missed it because I only tried
    # to break this function, never to feed it a small valid number.
    case "$1" in ''|*[!0-9.]*|*.*.*|.) return 1 ;; esac
    case "$1" in 0[0-9]*) return 1 ;; esac
    case "${1%%.*}" in ''|*[!0-9]*) return 1 ;; esac
    # NOT `-le 100`. Claude Code computes this field as `utilization * 100` with no clamp,
    # so it goes ABOVE 100 the moment a limit is exceeded - the binary's own documentation
    # of the sibling `spend_limit` field says so in as many words: "0-100, above 100 once
    # exceeded". Rejecting 101 threw away the whole five-hour block AT THE ONE MOMENT it is
    # worth reading, when you are blocked and want to know when it lifts. Reported by the
    # user on 2026-09-04 and reproduced here: at 101 the block vanished, countdown included.
    # A ceiling stays, because a percentage in the thousands is a broken field, not usage.
    [ "${1%%.*}" -le 1000 ] 2>/dev/null || return 1
    return 0
}
# An unbounded reset instant is accepted by the grammar and then produces a countdown of
# nonsense - "resets in 5000000d". Anything further out than a year is not a deadline
# this program can be looking at, so it is dropped like any other unusable field.
pk_reset() {
    pk_int "$1" || return 1
    [ "$1" -lt 4102444800 ] 2>/dev/null || return 1   # beyond 2100: not a real deadline
    return 0
}
pk_reset "$five_reset" || five_reset=""
pk_reset "$week_reset" || week_reset=""
pk_int "$ctx_pct"    || ctx_pct=0
pk_int "$ctx_tokens" || ctx_tokens=""
# Ten digits at most: a token count past a billion is a broken field, and the arithmetic
# below multiplies it by 200, which a twenty-digit value would overflow into a negative.
[ "${#ctx_tokens}" -le 10 ] || ctx_tokens=""
pk_int "$ctx_model_win" || ctx_model_win=""
[ "${#ctx_model_win}" -le 10 ] || ctx_model_win=""
[ "$ctx_pct" -le 100 ] 2>/dev/null || ctx_pct=100
pk_pct "$five_pct"   || five_pct=""
pk_pct "$week_pct"   || week_pct=""
dir=${cwd##*/}

# Session name from the transcript
session_name=""
if [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ] && [ -f "$transcript_path" ]; then
    session_name=$(grep '"type":"custom-title"' "$transcript_path" 2>/dev/null | jq -r '.customTitle // empty' 2>/dev/null | tail -1)
fi

# Colours
GREEN=$'\033[32m'
ORANGE=$'\033[33m'
BLUE=$'\033[34m'
CYAN=$'\033[36m'
GRAY=$'\033[90m'
# Red is a warning, so it is true-colour like the two below: the 16 basic colours belong
# to the terminal theme, and a near-monochrome theme repaints ANSI red as grey-teal (seen
# on iTerm2 "Black Metal"), which turns every alarm on this line into a neutral tint.
RED=$'\033[38;2;230;60;60m'
RESET=$'\033[0m'
GIT_GREEN=$'\033[38;2;0;200;0m'
GIT_ORANGE=$'\033[38;2;255;165;0m'

# --- Git ---
# The git commands are the slowest part of this script (on a large repository they are
# worth over 150ms on their own) and the state of a repository does not change from one
# instant to the next, so the result is cached on file for a few seconds, one per workdir.
# BSD and GNU `stat` do not share a syntax, and the difference is not a clean failure:
# GNU `stat -f` SUCCEEDS while reporting filesystem data instead of a timestamp, so a
# `bsd || gnu` fallback never reaches the fallback and feeds nonsense into arithmetic.
# The flavour is decided once, by asking for something only GNU accepts.
# Everything this script creates is private to its owner. Set once, at the top, rather
# than chmod-ing each file afterwards: a chmod after the write leaves a window in which
# the file is readable, and one forgotten call is enough to undo the whole intention.
# It covers the temporary files and the directories too.
umask 077

# Values that arrive from outside and end up inside a JSON string. Interpolating a path
# that contains a quote or a backslash produces something that is not JSON, and the
# caller reads that as our data being wrong rather than our formatting.
pk_json_escape() {
    local v=$1
    v=${v//\\/\\\\}
    v=${v//\"/\\\"}
    v=${v//$'\n'/ }
    v=${v//$'\t'/ }
    printf '%s' "$v"
}

PK_STAT=""
pk_mtime() {
    if [ -z "$PK_STAT" ]; then
        if stat -c %Y / >/dev/null 2>&1; then PK_STAT=gnu; else PK_STAT=bsd; fi
    fi
    if [ "$PK_STAT" = gnu ]; then
        stat -c %Y "$1" 2>/dev/null || echo 0
    else
        stat -f %m "$1" 2>/dev/null || echo 0
    fi
}
# An epoch formatted in LOCAL time: `date -r` on BSD, `date -d @` on GNU. Empty on a
# non-number rather than "now", because "now" is the one wrong answer that looks right.
pk_date() {
    case "$1" in *[!0-9]*|"") return 0 ;; esac
    if [ "$PK_STAT" = gnu ] || { [ -z "$PK_STAT" ] && stat -c %Y / >/dev/null 2>&1; }; then
        date -d "@$1" "$2" 2>/dev/null
    else
        date -r "$1" "$2" 2>/dev/null
    fi
}

GIT_CACHE_TTL=6
# The user id in the name: on Linux TMPDIR is often unset and everything lands in /tmp,
# which belongs to everybody. Two users on the same machine would fight over the same
# caches (plan, renewal, git) and would see each other's data. On macOS TMPDIR is already
# per user, but the suffix costs nothing and makes it true everywhere.
# AND THE HOME IN THE NAME TOO. The user id is not enough: one user, two HOMEs, one TMPDIR is
# exactly what a test suite or the installer is - a throwaway $HOME whose .claude.json says
# "Max 5x", drawn with the machine's real TMPDIR. The plan cache it wrote there was then read
# by the real sessions as THEIR plan: 51 phantom changes logged in two days (2026-09-15 and
# -17), and every "upgrade" back to the real plan rewrote RENEWAL_DAY to that day. The cache
# belongs to a HOME, so the HOME is part of the key. `cksum` is POSIX and costs nothing.
cache_dir="${TMPDIR:-/tmp}/cc-statusline-cache-$(id -u 2>/dev/null || echo 0)-$(printf '%s' "$HOME" | cksum | cut -d' ' -f1)"

# 🔴 AND THE NAME BEING PREDICTABLE IS THE PROBLEM, not the collision it was written for.
# Raised by an adversarial review on 2026-09-05. On a machine where TMPDIR is unset — the
# ordinary case on Linux — that path is in world-writable /tmp and ANY local user can guess
# it. Create it first, and every file this script writes there can be a symlink of their
# choosing: the status line follows it and truncates whatever the victim can write.
#
# So the directory is established ONCE, here, and it is repaired at the source rather than
# one file at a time: every cache in this program benefits, not just the newest one.
#   - created with mode 700 AT CREATION (`mkdir -m`), never created then chmod'ed: between
#     those two steps the directory is open, and that gap is the whole attack.
#   - if it already exists it has to be a real directory, NOT A SYMLINK, and owned by US.
#     `umask 077` protects a directory we made; it does nothing about one already sitting
#     there under somebody else's name.
#   - failing that we do not go without caching, and we do not write into it either: we
#     move to a private directory inside the user's own home, which is theirs by
#     definition. Caching is a speed feature; it is not worth a foothold.
pk_dir_is_ours() {
    [ -d "$1" ] || return 1
    [ -L "$1" ] && return 1
    # -O is "owned by the effective user" in test(1); portable across bash 3.2 and 5.
    [ -O "$1" ] || return 1
    return 0
}
if [ -e "$cache_dir" ] || [ -L "$cache_dir" ]; then
    pk_dir_is_ours "$cache_dir" || cache_dir="$HOME/.claude/statusline-cache"
else
    mkdir -m 700 -p "$cache_dir" 2>/dev/null || cache_dir="$HOME/.claude/statusline-cache"
fi
if [ "$cache_dir" = "$HOME/.claude/statusline-cache" ] && [ ! -d "$cache_dir" ]; then
    mkdir -m 700 -p "$cache_dir" 2>/dev/null || true
fi

# --- User configuration ---
# One file, read once, with a `sed` over a handful of lines: cheaper than a read per key
# scattered through the script. Every key is optional - with no file at all the script
# behaves exactly as it did before, which is the requirement for handing it to anyone.
#   UI_LANG=it|en|fr|de|es|ja|zh|auto   language of the labels (auto = from the locale)
#   PUBLISH_STATE=yes|no write the quota numbers to file for other tools
#   DISABLE=a,b,c        blocks to switch off: git,context,cache,plan,effort,auto,cost,
#                        5h,7d,billing,bmad (install.sh asks, and --disable changes it)
#   RESET_AT_RENEWAL=YYYY-MM-DD  the weekly counter is known to restart at that renewal
#                        (a plan change does it); see "A RESTART ANNOUNCED IN ADVANCE"
#   SESSION_JSON_DIR=<dir>  copy the input JSON to <dir>/<session_id>.json (block below)
# OFF unless the config says exactly `yes`. It used to default to "yes", with only the
# installer writing "no" - so anyone who copied this file by hand published their paths,
# session ids and usage figures without being asked. The default has to be the safe one:
# the installer is not the only way this file ends up on a machine.
PK_PUBLISH="no"; PK_DISABLE=""; PK_RESET_AT=""; PK_RENEW_TIME=""; PK_JSON_DIR=""
_pk_conf="$HOME/.claude/subscription.conf"
if [ -f "$_pk_conf" ]; then
    while IFS='=' read -r _pk_k _pk_v; do
        case "$_pk_k" in
            UI_LANG)       [ -z "${CC_STATUSLINE_LANG:-}" ] && [ "$_pk_v" != auto ] && CC_STATUSLINE_LANG=$_pk_v ;;
            PUBLISH_STATE) [ "$_pk_v" = yes ] && PK_PUBLISH=yes ;;
            DISABLE)       PK_DISABLE=$_pk_v ;;
            RESET_AT_RENEWAL) PK_RESET_AT=$_pk_v ;;
            RENEWAL_TIME)  PK_RENEW_TIME=$_pk_v ;;
            SESSION_JSON_DIR) PK_JSON_DIR=$_pk_v ;;
        esac
    done <<EOF
$(sed -nE 's/^[[:space:]]*(UI_LANG|PUBLISH_STATE|DISABLE|RESET_AT_RENEWAL|RENEWAL_TIME|SESSION_JSON_DIR)[[:space:]]*=[[:space:]]*([^#]*)$/\1=\2/p' "$_pk_conf" 2>/dev/null | sed 's/[[:space:]]*$//')
EOF
fi

# --- A copy of the input, one file per session, for a tool that reads it elsewhere ---
# SESSION_JSON_DIR=<absolute path, or ~/...> in subscription.conf: every redraw writes the JSON
# Claude Code handed this script, unchanged, to <dir>/<session_id>.json (mode 600 and, for a
# directory it has to create, 700: the umask 077 at the top; one that already exists keeps the
# mode its owner gave it). It is the
# only place that carries the effort level and the model the SESSION is really using - one
# chosen with /model or /effort for this session alone is in no transcript. A dashboard that
# shows every open session (a Stream Deck page, in the case it was written for) reads them.
# OFF unless the key is set: the file carries paths, session ids and usage figures, the same
# reason PUBLISH_STATE defaults to no. Before 1.4.26 this lived only as a hand-made addition to
# an installed copy, and every plain install erased it without a word.
# The write is atomic (a temporary file, then mv): a reader never sees half a file. A session
# id that is not letters, digits and dashes writes nothing - it becomes part of a path. A value
# that is neither absolute nor ~/... writes nothing: relative to what? The cwd changes.
case "$PK_JSON_DIR" in
    '~/'*) PK_JSON_DIR="$HOME/${PK_JSON_DIR#\~/}" ;;
    /*) ;;
    *) PK_JSON_DIR="" ;;
esac
# The id is also matched against the JSON as it arrived: the read that splits the fields trims
# surrounding spaces, so " abc " would otherwise be written as abc.json, over another session.
if [ -n "$PK_JSON_DIR" ]; then
    case "$input" in
        *"\"session_id\":\"$session_id\""*|*"\"session_id\": \"$session_id\""*) ;;
        *) session_id_raw_mismatch=1 ;;
    esac
    case "${session_id_raw_mismatch:-}$session_id" in
        ''|1*|*[!A-Za-z0-9-]*) ;;
        *) mkdir -p "$PK_JSON_DIR" 2>/dev/null \
               && printf '%s' "$input" > "$PK_JSON_DIR/.$session_id.$$" 2>/dev/null \
               && mv -f "$PK_JSON_DIR/.$session_id.$$" "$PK_JSON_DIR/$session_id.json" 2>/dev/null
           rm -f "$PK_JSON_DIR/.$session_id.$$" 2>/dev/null ;;
    esac
fi
# The instant RESET_AT_RENEWAL names, as epoch seconds; nothing when the line is absent or
# malformed. The time of day is RENEWAL_TIME, the billing instant; without it, midnight.
# Two readers: the restart detection and the window arithmetic (both explained where used).
pk_reset_at_ep() {
    local t=$PK_RENEW_TIME
    [ -n "$PK_RESET_AT" ] || return 0
    case "$t" in [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) ;; *) t="00:00" ;; esac
    case "$PK_RESET_AT" in
        [0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9])
            # BSD first (`-j -f`, and the seconds spelled out: left unset they are taken
            # from the clock), GNU second.
            date -j -f '%Y-%m-%d %H:%M:%S' "$PK_RESET_AT $t:00" +%s 2>/dev/null \
                || date -d "$PK_RESET_AT $t:00" +%s 2>/dev/null ;;
    esac
    return 0
}
# True when the block being asked about has been switched off by the user.
pk_off() { case ",${PK_DISABLE}," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }

# --- Language ---
# The locale picks the labels; anything unknown, missing or English falls back to English:
# the script has to be handed to anyone without them touching it first. Only the language
# tag is read (fr_CA and fr_FR are both French); CC_STATUSLINE_LANG=it|en|fr|de|es|ja|zh
# overrides, to try another language without changing the env.
# T_DAY_IDX is a printf format because the day counter is a prefix in the European languages
# (`d4/7`) and a suffix in Japanese and Chinese (`4日目/7`, `第4天/7`).
# "C" AND "POSIX" NAME NO LANGUAGE, so they are skipped rather than obeyed. A shell that
# exports LC_ALL=C - a common guard for scripts that compare numbers, since an Italian
# locale prints 0.4 as `0,40` - otherwise hid LANG=it_IT.UTF-8 behind it, and Claude Code
# hands that environment to every status-line render. Measured 2026-10-12: one session
# started with LC_ALL=C showed English while the two beside it, same machine and same LANG,
# showed Italian. Only the variables that carry a language tag decide.
_pk_loc=${CC_STATUSLINE_LANG:-}
if [ -z "$_pk_loc" ]; then
    for _pk_l in "${LC_ALL:-}" "${LC_MESSAGES:-}" "${LANG:-}"; do
        case "$_pk_l" in ""|C|C.*|POSIX) continue ;; esac
        _pk_loc=$_pk_l; break
    done
fi
case "$_pk_loc" in
    it|it_*|it.*|*_IT*) UI_LANG=it ;;
    fr|fr_*|fr.*)       UI_LANG=fr ;;
    de|de_*|de.*)       UI_LANG=de ;;
    es|es_*|es.*)       UI_LANG=es ;;
    ja|ja_*|ja.*)       UI_LANG=ja ;;
    zh|zh_*|zh.*)       UI_LANG=zh ;;
    *)                  UI_LANG=en ;;
esac
# Kept for anything downstream that still asks the old yes/no question.
[ "$UI_LANG" = it ] && LANG_IT=1 || LANG_IT=0
case "$UI_LANG" in
it)
    T_LEFT="resta";        T_RESETS="si azzera tra";  T_STILL="oggi ancora"
    T_OVER="oggi oltre di"; T_BILL="addebito"
    T_TODAY="oggi";        T_TOMORROW="domani";       T_IN="tra"
    T_DAY="g";             T_DAY_IDX="g%s";           T_OF="su"
    T_PACE="passo"
    T_DECSEP=","
    T_PAUSED="IN PAUSA";   T_STOPPED="FERMATA";   T_CRASH="CRASH"; T_MANUAL="FIX MANUALE"
    T_INTERRUPTED="INTERROTTA"; T_UNKNOWN="STATO IGNOTO"
    T_DEFERRED="rinviati";  T_GRACEFUL="stop a fine storia"
    T_CACHE="cache"
    T_AUTO_PRESENT="presente"; T_AUTO_ABSENT="assente"
    T_BEHIND="%s indietro"
    ;;
fr)
    T_LEFT="reste";        T_RESETS="reset dans";     T_STILL="auj. encore"
    T_OVER="auj. dépassé de"; T_BILL="prélèvement"
    T_TODAY="aujourd'hui"; T_TOMORROW="demain";       T_IN="dans"
    T_DAY="j";             T_DAY_IDX="j%s";           T_OF="sur"
    T_PACE="rythme"
    T_DECSEP=","
    T_PAUSED="EN PAUSE";   T_STOPPED="ARRÊTÉE";   T_CRASH="CRASH"; T_MANUAL="FIX MANUEL"
    T_INTERRUPTED="INTERROMPUE"; T_UNKNOWN="ÉTAT INCONNU"
    T_DEFERRED="reportés";  T_GRACEFUL="arrêt en fin de story"
    T_CACHE="cache"
    T_AUTO_PRESENT="présent"; T_AUTO_ABSENT="absent"
    T_BEHIND="%s de retard"
    ;;
de)
    T_LEFT="übrig";        T_RESETS="Reset in";       T_STILL="heute noch"
    T_OVER="heute drüber um"; T_BILL="Abbuchung"
    T_TODAY="heute";       T_TOMORROW="morgen";       T_IN="in"
    T_DAY="T";             T_DAY_IDX="T%s";           T_OF="von"
    T_PACE="Tempo"
    T_DECSEP=","
    T_PAUSED="PAUSIERT";   T_STOPPED="GESTOPPT";  T_CRASH="ABSTURZ"; T_MANUAL="MANUELLER FIX"
    T_INTERRUPTED="UNTERBROCHEN"; T_UNKNOWN="STATUS UNBEKANNT"
    T_DEFERRED="verschoben"; T_GRACEFUL="Stopp nach der Story"
    T_CACHE="Cache"
    T_AUTO_PRESENT="anwesend"; T_AUTO_ABSENT="abwesend"
    T_BEHIND="%s zurück"
    ;;
es)
    T_LEFT="queda";        T_RESETS="se reinicia en"; T_STILL="hoy aún"
    T_OVER="hoy excedido en"; T_BILL="cobro"
    T_TODAY="hoy";         T_TOMORROW="mañana";       T_IN="en"
    T_DAY="d";             T_DAY_IDX="d%s";           T_OF="de"
    T_PACE="ritmo"
    T_DECSEP=","
    T_PAUSED="EN PAUSA";   T_STOPPED="DETENIDA";  T_CRASH="CRASH"; T_MANUAL="FIX MANUAL"
    T_INTERRUPTED="INTERRUMPIDA"; T_UNKNOWN="ESTADO DESCONOCIDO"
    T_DEFERRED="aplazados"; T_GRACEFUL="parar al final de la story"
    T_CACHE="caché"
    T_AUTO_PRESENT="presente"; T_AUTO_ABSENT="ausente"
    T_BEHIND="%s atrás"
    ;;
ja)
    T_LEFT="残り";         T_RESETS="リセットまで";   T_STILL="今日あと"
    T_OVER="今日超過";     T_BILL="請求"
    T_TODAY="今日";        T_TOMORROW="明日";         T_IN="あと"
    T_DAY="日";            T_DAY_IDX="%s日目";        T_OF="/"
    T_PACE="ペース"
    T_DECSEP="."
    T_PAUSED="一時停止";   T_STOPPED="停止";      T_CRASH="クラッシュ"; T_MANUAL="手動修正"
    T_INTERRUPTED="中断";  T_UNKNOWN="状態不明"
    T_DEFERRED="件保留";   T_GRACEFUL="ストーリー終了後に停止"
    T_CACHE="キャッシュ"
    T_AUTO_PRESENT="在席"; T_AUTO_ABSENT="離席"
    T_BEHIND="%s版遅れ"
    ;;
zh)
    T_LEFT="剩余";         T_RESETS="距重置";         T_STILL="今日尚余"
    T_OVER="今日超出";     T_BILL="扣费"
    T_TODAY="今天";        T_TOMORROW="明天";         T_IN="还有"
    T_DAY="天";            T_DAY_IDX="第%s天";        T_OF="/"
    T_PACE="节奏"
    T_DECSEP="."
    T_PAUSED="已暂停";     T_STOPPED="已停止";    T_CRASH="崩溃"; T_MANUAL="手动修复"
    T_INTERRUPTED="已中断"; T_UNKNOWN="状态未知"
    T_DEFERRED="项推迟";   T_GRACEFUL="故事结束后停止"
    T_CACHE="缓存"
    T_AUTO_PRESENT="在场"; T_AUTO_ABSENT="离开"
    T_BEHIND="落后%s版"
    ;;
*)
    T_LEFT="left";         T_RESETS="resets in";      T_STILL="today still"
    T_OVER="today over by"; T_BILL="billed"
    T_TODAY="today";       T_TOMORROW="tomorrow";     T_IN="in"
    T_DAY="d";             T_DAY_IDX="d%s";           T_OF="of"
    T_PACE="pace"
    T_DECSEP="."
    T_PAUSED="PAUSED";     T_STOPPED="STOPPED";   T_CRASH="CRASH"; T_MANUAL="MANUAL FIX"
    T_INTERRUPTED="INTERRUPTED"; T_UNKNOWN="UNKNOWN STATE"
    T_DEFERRED="deferred";  T_GRACEFUL="stop after story"
    T_CACHE="cache"
    T_AUTO_PRESENT="present";  T_AUTO_ABSENT="away"
    T_BEHIND="%s behind"
    ;;
esac
# Key = the working path made safe for a filename. CAREFUL: in bash ${var: -N} on a
# string shorter than N returns the EMPTY string (zsh returns the whole thing instead):
# using that form, every short path ended up in the same cache file, and different
# sessions overwrote each other's branch.
cache_key=${cwd//\//_}
cache_key=${cache_key//[^A-Za-z0-9._-]/_}
if [ ${#cache_key} -gt 100 ]; then
    cache_key="${#cwd}_${cache_key:$(( ${#cache_key} - 90 ))}"
fi
git_cache="${cache_dir}/git${cache_key}"

# ONLY valid results are cached: an empty or truncated file must never be mistaken for
# "there is no repository here", or the branch would vanish from the line for as long as
# the cache lives.
git_info=""
git_cached=false
if [ -s "$git_cache" ]; then
    cache_age=$(( $(date +%s) - $(pk_mtime "$git_cache") ))
    if [ "$cache_age" -ge 0 ] && [ "$cache_age" -lt "$GIT_CACHE_TTL" ]; then
        cached_val=$(cat "$git_cache" 2>/dev/null)
        if [ -n "$cached_val" ]; then
            git_cached=true
            [ "$cached_val" = "NOGIT" ] || git_info="$cached_val"
        fi
    fi
fi

if ! pk_off git && [ "$git_cached" = false ] && git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
    # --show-current prints an empty line (without failing) when HEAD is detached:
    # during a rebase, say, or after checking out a tag. Without this check the branch
    # name would disappear from the status line.
    branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
    if [ -z "$branch" ]; then
        branch=$(git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
        branch="detached${branch:+ $branch}"
    fi

    has_changes=false
    has_untracked=false

    if ! git -C "$cwd" diff --quiet 2>/dev/null || ! git -C "$cwd" diff --cached --quiet 2>/dev/null; then
        has_changes=true
    fi
    if [ -n "$(git -C "$cwd" ls-files --others --exclude-standard 2>/dev/null)" ]; then
        has_untracked=true
    fi

    if [ "$has_changes" = true ] || [ "$has_untracked" = true ]; then
        branch_color="$GIT_ORANGE"
    else
        branch_color="$GIT_GREEN"
    fi

    changes=""
    [ "$has_changes" = true ] && changes="*"
    [ "$has_untracked" = true ] && changes="${changes}+"

    ahead=$(git -C "$cwd" rev-list @{u}..HEAD 2>/dev/null | wc -l | tr -d " ")
    unpushed=""
    if [ "$ahead" -gt 0 ] 2>/dev/null; then
        unpushed=" ${CYAN}↑$ahead${RESET}"
    fi

    behind=$(git -C "$cwd" rev-list HEAD..@{u} 2>/dev/null | wc -l | tr -d " ")
    unpulled=""
    if [ "$behind" -gt 0 ] 2>/dev/null; then
        unpulled=" ${RED}↓$behind${RESET}"
    fi

    # THE GITHUB MARK: shown when `origin` points at github.com, absent for any other host.
    # No second glyph for other hosts, because none has been seen rendered. The first cut
    # had this branch with the SAME codepoint on both arms, so it distinguished nothing; the
    # 2026-09-03 rewrite removed the dead branch meaning to keep the mark - and lost it, since
    # U+F09B is invisible in a diff and the line read `repo_icon=""` for twelve days. Asked
    # back on 2026-09-15 («lo rivoglio»). The test pins the BYTES of the glyph, not its look,
    # which is the only way a private-use character can be guarded.
    remote_url=$(git -C "$cwd" remote get-url origin 2>/dev/null)
    case "$remote_url" in *github.com*) repo_icon="" ;; *) repo_icon="" ;; esac
    branch_icon=""

    git_info=" ${repo_icon} ${branch_icon} ${branch_color}${branch}${changes}${RESET}${unpushed}${unpulled}"
fi

# Atomic write (another session might read the same file in the same instant). The "not a
# repository" case is stored as an explicit NOGIT marker, never as an empty string, so it
# cannot be confused with a write that went wrong.
if [ "$git_cached" = false ]; then
    mkdir -p "$cache_dir" 2>/dev/null
    tmp_cache="${git_cache}.$$"
    trap 'rm -f "$tmp_cache" 2>/dev/null' EXIT INT TERM
    { printf '%s' "${git_info:-NOGIT}" > "$tmp_cache" &&
        mv -f "$tmp_cache" "$git_cache"; } 2>/dev/null
fi

# --- Safety net for a vanishing branch ---
# It only fires in the genuinely anomalous case: the directory IS a git repository but the
# line is about to go out without a branch. It recovers the value on the spot and leaves a
# written trace, so a return of the defect is documented instead of reproduced from memory.
# Only emptiness coming FROM THE CACHE is checked: if the emptiness comes from a check
# just made, we already know there is no repository here, and repeating the check would
# only be one more process on every refresh.
if [ -z "$git_info" ] && [ "$git_cached" = true ] && git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
    fallback_branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
    [ -z "$fallback_branch" ] && fallback_branch="detached"
    git_info="  ${GIT_GREEN}${fallback_branch}${RESET}"

    # A debug log used to be written here, recording the working path and the branch
    # to a file that grew forever, with no gate and nobody asking for it. It existed to
    # catch a defect that has not recurred since it was fixed. Removed 2026-09-03: a
    # diagnostic that outlives its bug is just a log of where its user has been.
fi

# --- Directory ---
dir_display="${BLUE}${dir}${RESET}"

# A token count in the short form the context block uses: 850, 186K, 1M, 1.5M (the decimal
# separator follows the language). Rounded to the nearest unit shown. Sets PK_TOK instead of
# printing it, so the two calls per render cost no subshell.
pk_tokens() {
    local n=$1 d
    if [ "$n" -lt 1000 ]; then
        PK_TOK=$n
    elif [ "$n" -lt 999500 ]; then
        PK_TOK="$(( (n + 500) / 1000 ))K"
    else
        d=$(( (n + 50000) / 100000 ))
        if [ $(( d % 10 )) -eq 0 ]; then PK_TOK="$(( d / 10 ))M"
        else PK_TOK="$(( d / 10 ))${T_DECSEP}$(( d % 10 ))M"; fi
    fi
}

# --- Context window (uses used_percentage from the JSON) ---
context_info=""

if [ "$ctx_pct" -gt 0 ] 2>/dev/null; then
    # The bar itself (10 blocks)
    filled=$((ctx_pct / 10))
    empty=$((10 - filled))
    bar=""
    for ((i=0; i<filled; i++)); do bar+="█"; done
    for ((i=0; i<empty; i++)); do bar+="░"; done

    # Colour from how close AUTO-COMPACTION is, not from a fixed percentage.
    # Since Claude Code 2.1.336 used_percentage counts against the session's auto-compact
    # window W (as /context does), no longer against the model's full window. Compaction does
    # not fire at a fixed share of W: it fires when a fixed 33,000 tokens are left (13,000 plus
    # the max output tokens, capped at 20,000). On 200K that is 83.5% of W, on 300K 89%, on
    # 400K 91.75%, on 1M 96.7%. A fixed red line at 85% would therefore never be seen on a
    # 200K window - compaction comes first - and would be red with 120K tokens still free on 1M.
    # W is not in the payload, and context_window_size is the MODEL window, which is not W when
    # W was set lower. But total_input_tokens is exactly the numerator of used_percentage
    # (input + cache creation + cache read, in the binary), so W follows from the two. The
    # percentage is rounded, so W is only known to lie in tokens*100/(pct +- 0.5); the SMALLER
    # end is taken, which can only bring a colour half a point early, never late.
    # Orange from 80% of the way to compaction, red from 95%: on a 300K window that is 71% and
    # 85%, the 70/85 agreed on 2026-12-04, and on every other window the same distance from it.
    # Two environment variables move the trigger, and are read the way Claude Code reads them:
    # CLAUDE_CODE_MAX_OUTPUT_TOKENS (leading digits, ignored unless above zero) shrinks the
    # buffer only below 20,000; CLAUDE_AUTOCOMPACT_PCT_OVERRIDE (a leading decimal number,
    # 0 < n <= 100) can only bring compaction earlier, to n% of W minus the output reserve.
    # KNOWN LIMITS. Claude Code 2.1.335 and older measure the percentage against the MODEL
    # window: there W comes out as the model window, which is right unless the auto-compact
    # window was set lower. And when the window comes from a server-side experiment, the
    # override is applied by Claude Code to the model window instead, which this cannot see.
    # With no token count at all (an older Claude Code still) the fixed 70/85 is the fallback.
    ctx_color="$GIT_GREEN"
    if [ -n "$ctx_tokens" ]; then
        _cx_win=$(( ctx_tokens * 200 / (2 * ctx_pct + 1) ))
        _cx_out=20000
        _cx_v=${CLAUDE_CODE_MAX_OUTPUT_TOKENS:-}
        _cx_v=${_cx_v#"${_cx_v%%[![:space:]]*}"}; _cx_v=${_cx_v%%[!0-9]*}
        _cx_v=${_cx_v##+(0)}
        if [ -n "$_cx_v" ] && [ "${#_cx_v}" -le 9 ] && [ "$_cx_v" -lt 20000 ]; then
            _cx_out=$_cx_v
        fi
        _cx_base=$(( _cx_win - _cx_out ))
        _cx_point=$(( _cx_base - 13000 ))
        # The override as parseFloat reads it: "50", "50.5", "+50", " 50junk" all count, "abc"
        # does not. Kept in hundredths, so the arithmetic stays in whole numbers.
        _cx_v=${CLAUDE_AUTOCOMPACT_PCT_OVERRIDE:-}
        _cx_v=${_cx_v#"${_cx_v%%[![:space:]]*}"}
        _cx_v=${_cx_v#+}
        if [[ "$_cx_v" =~ ^([0-9]{0,3})(\.([0-9]*))? ]] && [ -n "${BASH_REMATCH[1]}${BASH_REMATCH[3]}" ]; then
            _cx_i=${BASH_REMATCH[1]##+(0)}; _cx_f="${BASH_REMATCH[3]}00"; _cx_f=${_cx_f:0:2}
            _cx_f=${_cx_f#0}
            _cx_h=$(( ${_cx_i:-0} * 100 + ${_cx_f:-0} ))
            if [ "$_cx_h" -gt 0 ] && [ "$_cx_h" -le 10000 ] && [[ ! "$_cx_v" =~ ^[0-9]{4} ]]; then
                _cx_alt=$(( _cx_base * _cx_h / 10000 ))
                [ "$_cx_alt" -lt "$_cx_point" ] && _cx_point=$_cx_alt
            fi
        fi
        if [ "$_cx_point" -le 0 ] || [ $(( ctx_tokens * 100 )) -ge $(( _cx_point * 95 )) ]; then
            ctx_color="$RED"
        elif [ $(( ctx_tokens * 100 )) -ge $(( _cx_point * 80 )) ]; then
            ctx_color="$ORANGE"
        fi
    elif [ "$ctx_pct" -ge 85 ]; then
        ctx_color="$RED"
    elif [ "$ctx_pct" -ge 70 ]; then
        ctx_color="$ORANGE"
    fi

    # THE BRACKET IS A WARNING, not a fixture: "62% (186K/300K)🗜️" appears only when the
    # auto-compact window W is SMALLER than the model window M (an autoCompactWindow setting, or
    # a tuned "auto" value). Then the percentage counts against W, not against the capacity the
    # model label shows ("[Opus 5.5 - 1M]"), and the bracket says so: the tokens in, out of W,
    # with a clamp for compaction. When W is M the label already says what 62% is of.
    # The tokens are total_input_tokens, the exact numerator of used_percentage.
    # W is not in the payload; context_window_size is M. Both bounds of W follow from the
    # rounding (Math.round, half up): round(100*t/W) = p holds exactly for
    # 200t/(2p+1) < W <= 200t/(2p-1). W can be ANY whole number from 100,000 up - a typed
    # "310k" is as valid as "300k", and server experiments use 500K and 600K - so no figure is
    # guessed for being round (an adversarial review on 2026-12-05 showed 310K printed as 300K).
    # Instead the bounds are REMEMBERED per session and intersected on every render: W does not
    # move inside a session, so each new reading can only narrow it. A new model (M changes) or
    # a new /autocompact (the bounds stop overlapping) starts the record again.
    # When M lies inside the bounds, W may be M - the common case, and the only one on Claude
    # Code 2.1.335 and older - and no bracket is shown: a missing warning, never a false one.
    # Otherwise W is printed rounded to the finest step (1K, 5K, 10K, 50K) at which every value
    # still inside the bounds rounds to the same figure, and only while that step is at most a
    # fifth of W: what is printed is never off by more than a tenth, and a round W is exact.
    # Worked example, a typical start (some 30,000 tokens in): a 300K window reads 10%, the
    # bounds are 285,715..315,789, and both ends round to 300K at the 50K step.
    # With no token count or no model window there is nothing to compare, and no bracket.
    ctx_size=""
    _cs_w=""
    if [ -n "$ctx_tokens" ] && [ "$ctx_tokens" -gt 0 ] && [ -n "$ctx_model_win" ] && [ "$ctx_model_win" -gt 0 ]; then
        _cs_lo=$(( ctx_tokens * 200 / (2 * ctx_pct + 1) + 1 ))
        if [ "$ctx_pct" -ge 100 ]; then
            _cs_lo=1      # clamped at 100: the context may already be past W
        fi
        _cs_hi=$(( ctx_tokens * 200 / (2 * ctx_pct - 1) ))
        # The reading on its own, before any record narrows it: when IT is compatible with M,
        # no bracket, whatever the record says. A record that still overlaps after a change of
        # window (700K, then back to 1M right after a compaction) would otherwise keep a stale
        # 700K alive - found by the follow-up review on 2026-12-05.
        _cs_rawhi=$_cs_hi
        # The record: "M lo hi", one small file per session in the private cache directory.
        _cs_key=${session_id:-}
        if [ -z "$_cs_key" ]; then _cs_key=${transcript_path##*/}; _cs_key=${_cs_key%.jsonl}; fi
        case "$_cs_key" in ''|null|*[!A-Za-z0-9_-]*) _cs_key="" ;; esac
        if [ -n "$_cs_key" ] && [ -d "$cache_dir" ] && [ -w "$cache_dir" ]; then
            _cs_file="$cache_dir/ctxwin-$_cs_key"
            _cs_m=""; _cs_plo=""; _cs_phi=""
            [ -f "$_cs_file" ] && read -r _cs_m _cs_plo _cs_phi < "$_cs_file" 2>/dev/null
            if [ "$_cs_m" = "$ctx_model_win" ] && pk_int "$_cs_plo" && pk_int "$_cs_phi" \
               && [ "${#_cs_plo}" -le 10 ] && [ "${#_cs_phi}" -le 10 ]; then
                [ "$_cs_plo" -gt "$_cs_lo" ] && _cs_nlo=$_cs_plo || _cs_nlo=$_cs_lo
                [ "$_cs_phi" -lt "$_cs_hi" ] && _cs_nhi=$_cs_phi || _cs_nhi=$_cs_hi
                # Bounds that no longer overlap mean W changed: the new reading wins alone.
                if [ "$_cs_nlo" -le "$_cs_nhi" ]; then _cs_lo=$_cs_nlo; _cs_hi=$_cs_nhi; fi
            fi
            if [ "$_cs_m $_cs_plo $_cs_phi" != "$ctx_model_win $_cs_lo $_cs_hi" ]; then
                { printf '%s %s %s\n' "$ctx_model_win" "$_cs_lo" "$_cs_hi" > "$_cs_file.$$" \
                    && mv -f "$_cs_file.$$" "$_cs_file"; } 2>/dev/null
            fi
        fi
        if [ "$ctx_model_win" -gt "$_cs_rawhi" ] && [ "$ctx_model_win" -gt "$_cs_hi" ]; then
            for _cs_step in 1000 5000 10000 50000; do
                [ $(( _cs_step * 5 )) -le "$_cs_lo" ] || break
                _cs_a=$(( (_cs_lo + _cs_step / 2) / _cs_step ))
                _cs_b=$(( (_cs_hi + _cs_step / 2) / _cs_step ))
                if [ "$_cs_a" -eq "$_cs_b" ]; then _cs_w=$(( _cs_a * _cs_step )); break; fi
            done
        fi
        # Only a window SMALLER than the model's is a warning worth a bracket.
        if [ -n "$_cs_w" ] && [ "$_cs_w" -gt 0 ] && [ "$_cs_w" -lt "$ctx_model_win" ]; then
            pk_tokens "$ctx_tokens"; ctx_size=$PK_TOK
            pk_tokens "$_cs_w"
            # U+1F5DC CLAMP + U+FE0F, written as bytes: the selector is invisible in an editor
            # and dropped by some, so it lives in the source as escapes (guarded by a byte test).
            ctx_size=" (${ctx_size}/${PK_TOK})"$'\xf0\x9f\x97\x9c\xef\xb8\x8f'
        fi
    fi

    context_info=" ${ctx_color}${bar} ${ctx_pct}%${ctx_size}${RESET}"
fi

# --- The model, with the capacity of its context window: "[Opus 5.5 - 1M]" ---
# context_window_size is the model window, so the label says how much the model can hold and
# the bracket above only has to speak when compaction comes earlier. A display name that
# already carries the size in a trailing "(1M context)" loses it, so the size is not said twice.
model_label=$model
# Stripped only when the size is put back: with no context_window_size, "(1M context)" is the
# only place the capacity is said, and it stays.
if [ -n "$ctx_model_win" ] && [ "$ctx_model_win" -gt 0 ]; then
    case "$model_label" in *" ("*"context)") model_label=${model_label% (*} ;; esac
    pk_tokens "$ctx_model_win"
    model_label="${model_label} - ${PK_TOK}"
fi

# --- Rate limits (Claude.ai subscribers only, visible after the first answer) ---
# The presence of these fields marks a subscription user (Pro/Max), NOT pay-per-use API.
# used_percentage is the quota consumed against the plan; at 100 or above the user may have
# entered overage (extra pay-as-you-go credits), which is the closest thing to "real spend"
# available in the hook JSON (there is no field with the overage amount in dollars).
rate_info=""

is_subscriber=false
if [ -n "$five_pct" ] || [ -n "$week_pct" ]; then
    is_subscriber=true
fi

# --- Persisting the rate limits, for other tools (not for the bar) ---
# Claude Code passes these values to THIS process only, on stdin: nobody else sees them.
# A tool that has to decide "can I start a run with the quota that is left?" therefore has no
# way to read them. We write them to a known, stable file: no fork (printf builtin plus a
# redirect), so it does not weigh on a script re-run every few seconds.
# We write ONLY when the data is really there: a file with empty fields would be worse than no
# file at all, because a tool would read it as "zero quota" rather than "I do not know".
#
# TWO SESSIONS WERE OVERWRITING EACH OTHER - measured 2026-08-20, 9 samples out of 20 (45%).
# The comment on the twin block below (per-session context) had already diagnosed this exact
# failure and fixed it, but this block had been left as a single shared file on the grounds that
# "the quota belongs to the account, not to the session". True of the QUOTA, false of the DATA:
# what arrives on stdin is the snapshot taken at THIS session's last answer. A session left open
# and idle for days keeps rewriting its old snapshot over the live one, and since `stamp` is reset
# to "now" on every write, stale data presents itself as fresh: measured a 5-hour window that had
# reset 4.17 DAYS earlier, reporting 38% consumed against a true 72%. The error ALWAYS goes the
# permissive way -> the quota brake lets you through.
#
# The writing rule, with no fork (builtins only), so the cost stays at zero:
#   the shared file is written only if our snapshot is AT LEAST AS FRESH as the one on disk.
#   The yardstick is NOT `stamp` (always "now" for whoever writes) but `five_hour_resets_at`,
#   which only moves when a session actually receives a new answer. Within the same window the
#   HIGHER consumption wins, because inside a window the quota can only go up.
# The per-session file is ALWAYS written, so a conflict stays diagnosable after the fact.
#
# WHAT THIS RULE CANNOT DO, said plainly, because a reader will otherwise assume more.
# The payload carries no observation timestamp and no sequence number, so two snapshots
# that share a five-hour deadline cannot be ordered at all. Inside that one window the
# rule assumes consumption only rises - true except immediately after a mid-window
# counter reset, where the newer snapshot is the LOWER one and loses. That case is not
# solvable from this data. It is why the published file carries `ts`, and why every
# reader is expected to reject a reading older than its own tolerance rather than trust
# the arbitration to have been right.
# Everything below writes into ~/.claude. If that directory is missing or not writable -
# an unusable HOME, a full disk, a read-only mount - a redirection towards it is reported
# by the SHELL ITSELF, before the command's own `2>/dev/null` can suppress anything, and
# four "Not a directory" lines end up printed inside the status line. Measured 2026-09-03
# by running with HOME=/dev/null. A status line that prints errors is a status line that
# gets uninstalled, so writability is established once, here, and nothing is attempted
# when it fails.
PK_CAN_WRITE=no
if [ -d "$HOME/.claude" ] && [ -w "$HOME/.claude" ]; then
    PK_CAN_WRITE=yes
fi

if [ "$is_subscriber" = true ] && [ "$PK_CAN_WRITE" = yes ]; then
    _rl_now=$(date +%s)
    _rl_sid=""
    if [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ]; then
        _rl_sid=${transcript_path##*/}; _rl_sid=${_rl_sid%.jsonl}
    fi
    # ULTRA: A PLAN WITH NO FIVE-HOUR WINDOW AT ALL. Measured 2026-12-14 at 04:28: on the switch
    # from Max 5x to Ultra, Claude Code stopped sending the `five_hour` block for good, and the
    # live weekly figure read 0% at an unchanged deadline after 93%. Every rule below reads "no
    # live five-hour deadline" as "an old reading", so nothing was published again: the shared
    # file and quota-state froze, the spend guard turned YELLOW (= RED, no run could start) and
    # the agent governor, finding the reading too old, stopped braking at all.
    # EVERYTHING ADDED FOR IT IS GATED ON THE BLOCK BEING ABSENT (`five_reset` empty). A reading
    # that carries a five-hour block - live or past - takes exactly the 1.4.20 path, byte for
    # byte, so a return to a Max plan changes nothing (Ema, 2026-12-14 04:54).
    # Without the window, what orders two readings is the MODEL RESPONSE that produced them: the
    # `timestamp` of the last top-level `type: assistant` entry of the transcript (not the
    # "<synthetic>" one Claude Code writes on an interrupt; not a local entry - a slash command,
    # a `!` line - which is dated too and carries no new reading). It is published as `resp_ts`,
    # appended after the original keys and only on such readings, so a later reading can tell
    # whether it is newer than the one on disk; `stamp` cannot, it is "now" for every writer.
    #   new  the response is at most ten minutes old: a reading that may replace the shared one
    #   tie  up to five hours old (a five-hour window's lifetime): it may only re-publish the
    #        SAME reading (resp_ts equal), which keeps quota-state fresh while the account idles,
    #        as a Max session with a live window does
    _rl_resp=""; _rl_nowin=no; _rl_rfield=""
    if [ -z "$five_reset" ] && [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ] \
       && [ -f "$transcript_path" ]; then
        _rl_rts=$(tail -c 65536 "$transcript_path" 2>/dev/null \
            | jq -Rr 'fromjson? | objects | select(.type == "assistant" and ((.message.model // "") != "<synthetic>")) | .timestamp | strings' 2>/dev/null \
            | tail -n 1)
        # The MILLISECONDS are kept for the ordering: two sessions answered within the same
        # second, on either side of a restart, are otherwise equal and hand the file back and
        # forth (Codex review 2026-12-14, round 2). Seconds still measure the age.
        _rl_rms=000
        case "$_rl_rts" in *.*) _rl_rms=${_rl_rts#*.}; _rl_rms=${_rl_rms%Z}; _rl_rms="${_rl_rms}000"; _rl_rms=${_rl_rms:0:3} ;; esac
        case "$_rl_rms" in [0-9][0-9][0-9]) ;; *) _rl_rms=000 ;; esac
        _rl_rts=${_rl_rts%%.*}; _rl_rts=${_rl_rts%Z}
        case "$_rl_rts" in
            [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]) ;;
            *) _rl_rts="" ;;
        esac
        [ -n "$_rl_rts" ] && _rl_resp=$(date -j -u -f '%Y-%m-%dT%H:%M:%S' "$_rl_rts" +%s 2>/dev/null \
                                       || date -u -d "${_rl_rts}Z" +%s 2>/dev/null)
        pk_int "$_rl_resp" || _rl_resp=""
    fi
    if [ -n "$_rl_resp" ]; then
        _rl_rage=$(( _rl_now - _rl_resp ))
        if [ "$_rl_rage" -ge -60 ] && [ "$_rl_rage" -le 600 ]; then _rl_nowin=new
        elif [ "$_rl_rage" -gt 600 ] && [ "$_rl_rage" -le 18000 ]; then _rl_nowin=tie
        fi
        _rl_respms=$(( _rl_resp * 1000 + 10#$_rl_rms ))     # resp_ts is in MILLISECONDS
        [ "$_rl_nowin" != no ] && _rl_rfield=",\"resp_ts\":$_rl_respms"
    fi
    # A RESTART-SHAPED DROP, by the rule the restart block applies below: ten points or more,
    # landing at or under 15%.
    # quota-origin written from a response NEWER than ours: with publication off until a moment
    # ago it may know of a restart the shared file never saw, and ours is from before it
    # (Codex review 2026-12-14).
    pk_origin_newer() {
        local _l="" _r=""
        { read -r _l < "$HOME/.claude/quota-origin"; } 2>/dev/null || return 1
        case "$_l" in *'"resp_ts":'*) _r=${_l#*\"resp_ts\":}; _r=${_r%%[,\}]*} ;; *) return 1 ;; esac
        pk_int "$_r" && [ "$_rl_respms" -lt "$_r" ] 2>/dev/null
    }
    pk_restart_shape() {   # $1 previous weekly %, $2 this weekly %
        [ -n "$1" ] && [ -n "$2" ] && [ $(( $1 - $2 )) -ge 10 ] 2>/dev/null && [ "$2" -le 15 ] 2>/dev/null
    }
    _rl_payload=$(printf '{"stamp":%s,"five_hour_used_pct":"%s","seven_day_used_pct":"%s","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"%s"%s}' \
        "$_rl_now" "$five_pct" "$week_pct" "$five_reset" "$week_reset" "$(pk_json_escape "$_rl_sid")" "$_rl_rfield")

    # 1. the per-session file: unconditional among the writers, but still gated by the
    # user's answer. Everything under this heading is DATA PUBLISHED FOR OTHER TOOLS -
    # paths, session ids and usage figures - and it is off unless somebody asked for it.
    # The first version gated only `quota-state`, so answering "no" still left these on
    # disk; the README even claimed nothing was written. Measured 2026-09-03.
    # THE READINGS LOG decides here whether this redraw carries a NEW reading, and writes
    # its line further down, once the plan is known (see "THE READINGS LOG" below). The
    # per-session file is about to be overwritten, so this is the last moment its previous
    # content - this session's previous reading - can still be compared. A redraw repeats the
    # numbers of the session's last API response; only a response changes them. So a session
    # idle for hours writes nothing, and every session writes when ITS reading moves - those
    # the shared file turns down included, which is the point: a counter that restarts inside
    # one five-hour window loses that arbitration (see below), and it is exactly the reading
    # the log exists to keep.
    _rl_journal=no
    if [ "$PK_PUBLISH" != no ] && [ -n "$_rl_sid" ]; then
        _rl_dir="$HOME/.claude/rate-limits.d"
        _rl_prev=""
        # The redirection inside the braces: an input that cannot be opened is reported by
        # the shell before a `2>/dev/null` written after it applies (Codex review 2026-11-15).
        [ -f "$_rl_dir/$_rl_sid.json" ] && { { read -r _rl_prev < "$_rl_dir/$_rl_sid.json"; } 2>/dev/null || _rl_prev=""; }
        # Into a variable, not through `$(...)`: three subshells on every redraw of every
        # session is the cost this must not add. A field the old file lacks reads as "-",
        # which no real value equals, so a first reading is always a new one.
        _rl_pk() { case "$_rl_prev" in *"\"$1\":\""*) _rl_pv=${_rl_prev#*\"$1\":\"}; _rl_pv=${_rl_pv%%\"*} ;; *) _rl_pv="-" ;; esac; }
        _rl_pk seven_day_used_pct;  [ "$_rl_pv" = "$week_pct" ]   || _rl_journal=yes
        _rl_pk seven_day_resets_at; [ "$_rl_pv" = "$week_reset" ] || _rl_journal=yes
        _rl_pk five_hour_resets_at; [ "$_rl_pv" = "$five_reset" ] || _rl_journal=yes
        # The figures are kept AS RECEIVED: further down, `five_pct` may be replaced by a
        # higher one another session published for the same window, and a log line mixing
        # this session's weekly figure with another's five-hour one describes no reading.
        _qr_week=$week_pct; _qr_five=$five_pct
        [ -d "$_rl_dir" ] || mkdir -p "$_rl_dir" 2>/dev/null
        { printf '%s\n' "$_rl_payload" > "$_rl_dir/$_rl_sid.json.$$" \
            && mv -f "$_rl_dir/$_rl_sid.json.$$" "$_rl_dir/$_rl_sid.json"; } 2>/dev/null
    fi

    # 2. the shared file, the one tools read: only if we are the freshest.
    #
    # THE WHOLE READ-COMPARE-WRITE IS TAKEN UNDER A LOCK. `mkdir` is the one filesystem
    # operation that is atomic everywhere and needs no extra tool: it either creates the
    # directory or fails, and only one caller can win. Without it two redraws landing
    # together both compare themselves against the same old value, both conclude they are
    # fresher, and the loser writes last.
    # A lock does NOT fix the ordering ambiguity documented above - that needs a field the
    # payload does not carry - and saying otherwise would be the comfortable lie. It fixes
    # the race, which is a different and cheaper problem.
    # A lock left behind by a killed process would block every future write, so one older
    # than a minute is taken over rather than waited for: this guards a status line, and a
    # status line that stalls is worse than one that occasionally loses a sample.
    # THE LOCK CARRIES A TOKEN, and a holder releases only its own. Without that, the
    # takeover rule eats itself: a process paused for a minute has its lock removed, a
    # second process takes it, and when the first wakes up its unconditional release
    # deletes the SECOND one's lock - leaving the file unprotected precisely during the
    # window the lock existed for. The token makes release conditional on still owning it.
    _rl_lock="$HOME/.claude/.rate-limits.lock"
    _rl_token="$$-$_rl_now"
    _rl_locked=no
    if mkdir "$_rl_lock" 2>/dev/null; then
        { printf '%s\n' "$_rl_token" > "$_rl_lock/owner"; } 2>/dev/null
        _rl_locked=yes
    elif [ -d "$_rl_lock" ]; then
        # A lock left behind by a killed process must not block a status line forever.
        # Sixty seconds is far longer than any redraw and far shorter than a session.
        _rl_lock_age=$(( _rl_now - $(pk_mtime "$_rl_lock") ))
        if [ "$_rl_lock_age" -gt 60 ] 2>/dev/null; then
            # Taking over goes through a RENAME, which is atomic: only one process can
            # succeed in moving the stale directory aside, so nobody can delete a lock
            # that somebody else took in the meantime. Removing it in place left a gap
            # between "I saw it was old" and "I removed it" - long enough for another
            # process to acquire a fresh one and have it deleted underneath.
            _rl_dead="$_rl_lock.dead.$$"
            if mv "$_rl_lock" "$_rl_dead" 2>/dev/null; then
                rm -rf "$_rl_dead" 2>/dev/null || true
            fi
            if mkdir "$_rl_lock" 2>/dev/null; then
                { printf '%s\n' "$_rl_token" > "$_rl_lock/owner"; } 2>/dev/null
                _rl_locked=yes
            fi
        fi
    fi
    # Releases the lock, but only if it is still ours.
    pk_unlock() {
        local held=""
        [ "$_rl_locked" = yes ] || return 0
        [ -r "$_rl_lock/owner" ] && read -r held < "$_rl_lock/owner" 2>/dev/null
        if [ "$held" = "$_rl_token" ]; then
            rm -f "$_rl_lock/owner" 2>/dev/null || true
            rmdir "$_rl_lock" 2>/dev/null || true
        fi
        _rl_locked=no
    }
    _rl_write=yes
    _rl_old=""; _rl_o7p=""; _rl_o7r=""; _rl_o5=""; _rl_o5p=""
    _rl_fresh=no          # la nostra fotografia e' almeno fresca quanto quella su disco?
    _wp_int=${week_pct%%.*}                    # il server manda anche "14.000000000000002"
    [ -f "$HOME/.claude/rate-limits.json" ] &&
        { read -r _rl_old < "$HOME/.claude/rate-limits.json" 2>/dev/null || _rl_old=""; }
    if [ "$_rl_nowin" != no ]; then
        # A READING WITH NO FIVE-HOUR BLOCK AND A RECENT RESPONSE (see ULTRA above). Ordered by
        # the response, never by a deadline it does not have.
        _rl_osr=""; _rl_ost=""
        case "$_rl_old" in *'"five_hour_resets_at":"'*) _rl_o5=${_rl_old#*\"five_hour_resets_at\":\"}; _rl_o5=${_rl_o5%%\"*} ;; esac
        case "$_rl_old" in *'"seven_day_used_pct":"'*) _rl_o7p=${_rl_old#*\"seven_day_used_pct\":\"}; _rl_o7p=${_rl_o7p%%\"*}; _rl_o7p=${_rl_o7p%%.*} ;; esac
        case "$_rl_old" in *'"seven_day_resets_at":"'*) _rl_o7r=${_rl_old#*\"seven_day_resets_at\":\"}; _rl_o7r=${_rl_o7r%%\"*} ;; esac
        case "$_rl_old" in *'"resp_ts":'*) _rl_osr=${_rl_old#*\"resp_ts\":}; _rl_osr=${_rl_osr%%[,\}]*} ;; esac
        case "$_rl_old" in *'"stamp":'*) _rl_ost=${_rl_old#*\"stamp\":}; _rl_ost=${_rl_ost%%[,\}]*} ;; esac
        pk_int "$_rl_osr" || _rl_osr=""; pk_int "$_rl_ost" || _rl_ost=""
        pk_int "$_rl_o7p" || _rl_o7p=""
        if [ -z "$_rl_old" ]; then
            # Nobody has published: only a response of the last ten minutes may be the first.
            if [ "$_rl_nowin" = new ]; then _rl_fresh=yes; else _rl_write=no; fi
        elif [ -n "$_rl_o7r" ] && [ -n "$week_reset" ] && [ "$week_reset" -lt "$_rl_o7r" ] 2>/dev/null; then
            _rl_write=no                       # an older weekly window never wins
        elif [ -n "$_rl_osr" ]; then
            # Both readings carry their response: the newer one wins, an equal one re-publishes
            # itself. A LOWER newer reading is published too - it is the newer truth, a restart
            # or the server correcting itself. Two sessions on either side of a restart can no
            # longer hand the file back and forth (Codex review 2026-12-14: 0, 93, 0, 93, and a
            # restart detected again at every 0).
            # A `tie` reading (response 10 min - 5 h old) re-publishes only ITSELF: equal, never
            # merely newer - an old response must not date a restart "now" (Codex, round 2).
            if { [ "$_rl_nowin" = new ] && [ "$_rl_respms" -ge "$_rl_osr" ] 2>/dev/null; } \
               || [ "$_rl_respms" -eq "$_rl_osr" ] 2>/dev/null; then
                _rl_fresh=yes
            else
                _rl_write=no
            fi
        elif [ "$_rl_nowin" != new ]; then
            _rl_write=no                       # an old response cannot displace a file it cannot order
        elif [ "$_rl_o5" -gt "$_rl_now" ] 2>/dev/null \
             && ! [ "$_rl_resp" -gt "${_rl_ost:-0}" ] 2>/dev/null; then
            # The file on disk still has a LIVE five-hour window and was written after our
            # response: a Max session is active and keeps it current. Ours is the older reading
            # (the response that landed just before its own window closed).
            _rl_write=no
        elif [ "$_rl_o7r" = "$week_reset" ] && [ -n "$_rl_o7p" ] && [ "$_wp_int" -lt "$_rl_o7p" ] 2>/dev/null \
             && { pk_origin_newer \
                  || { ! pk_restart_shape "$_rl_o7p" "$_wp_int" \
                       && ! { [ -n "$_rl_ost" ] && [ "$_rl_resp" -gt "$_rl_ost" ] 2>/dev/null; }; }; }; then
            # A file with no response to order against (written by 1.4.20, or by a reading with a
            # past deadline): within the same week only a restart may lower it. The Ultra switch
            # itself is this case - 93% published by Max, 0% from the first Ultra response.
            # UNLESS OUR RESPONSE IS YOUNGER THAN THE FILE ITSELF. The reading in a file is never
            # younger than the moment it was written, so a response after that `stamp` is the
            # newer truth, and within one week a counter only falls by a restart or a correction
            # of the server: whatever it lands on. (Written 2026-12-14 while chasing a 58%
            # that refused to replace an 81% file; the 58% later turned out to be an idle
            # session redrawing the day-old figure, whose response is too old to reach this
            # branch at all. The rule stands on the ordering argument alone: a response newer
            # than the file it would replace cannot be the older reading.)
            _rl_write=no
        else
            _rl_fresh=yes
        fi
    elif [ -n "$_rl_old" ] && [ "${_rl_old#*\"five_hour_resets_at\":\"}" != "$_rl_old" ]; then
        _rl_o5=${_rl_old#*\"five_hour_resets_at\":\"}; _rl_o5=${_rl_o5%%\"*}
        _rl_o7p=${_rl_old#*\"seven_day_used_pct\":\"}; _rl_o7p=${_rl_o7p%%\"*}
        _rl_o7p=${_rl_o7p%%.*}
        _rl_o5p=${_rl_old#*\"five_hour_used_pct\":\"}; _rl_o5p=${_rl_o5p%%\"*}
        pk_pct "$_rl_o5p" || _rl_o5p=""     # someone else's file: a value, not a promise
        _rl_o7r=${_rl_old#*\"seven_day_resets_at\":\"}; _rl_o7r=${_rl_o7r%%\"*}
        # A shared file whose window has already expired has no say: anyone replaces it.
        if [ "$_rl_o5" -gt "$_rl_now" ] 2>/dev/null; then
            # A snapshot WITHOUT `five_hour_resets_at` is not comparable, and has to be treated
            # as the oldest, not the freshest. Measured 2026-09-03 at 12:49: some sessions
            # (agents, secondary panes) receive a JSON where that field is empty; `[ "" -lt N ]`
            # fails, the error is suppressed, and the "no" branch was never taken -> the stale
            # sample won. Here the direction is explicit: you win by proving you are fresh, not
            # by failing the comparison.
            # A snapshot from an OLDER WEEKLY WINDOW must never win, whatever its
            # five-hour deadline says. This was not checked at all, and it is a real
            # hole: the weekly reset and the five-hour reset move independently.
            if [ -n "$_rl_o7r" ] && [ -n "$week_reset" ] \
               && [ "$week_reset" -lt "$_rl_o7r" ] 2>/dev/null; then
                _rl_write=no
            elif ! [ "$five_reset" -ge "$_rl_o5" ] 2>/dev/null; then
                _rl_write=no                       # field missing, or an earlier window
            elif [ "$five_reset" -eq "$_rl_o5" ] 2>/dev/null \
                 && [ "$_wp_int" -lt "$_rl_o7p" ] 2>/dev/null; then
                _rl_write=no                       # stessa finestra, ma qualcuno ha visto consumare di piu'
            elif [ "$five_reset" -eq "$_rl_o5" ] 2>/dev/null \
                 && [ "${_rl_o5p:-}" != "" ] \
                 && awk -v a="$five_pct" -v b="$_rl_o5p" 'BEGIN{ exit !(a < b) }' 2>/dev/null; then
                # 🔴 THE FIVE-HOUR PERCENTAGE DECIDES TOO, and leaving it out is what made the
                # shared number BOUNCE. Measured 2026-09-05 over 45 minutes inside one window:
                # 49, 52, 51, 49, 54, 49, 55, 49, 56. The weekly percentage above is a coarse
                # integer, so most sessions TIE on it, and a tie handed the file to whoever
                # redrew last - including a session idle for half an hour, publishing the
                # snapshot it was handed at its own last API call. Consumption cannot fall
                # inside a window, so a LOWER five-hour reading is simply an older one, and it
                # must not win. This is the finer-grained tiebreak the weekly integer cannot be.
                _rl_write=no
            else
                _rl_fresh=yes
            fi
        else
            _rl_fresh=yes                          # aggregato scaduto: la nostra vale comunque di piu'
        fi
    else
        _rl_fresh=yes                              # nessun aggregato: siamo i primi
    fi
    # A READING WITH NO LIVE FIVE-HOUR WINDOW IS AN OLD ONE, and it writes no shared state
    # (its own per-session file, above, is still written). The
    # numbers in the payload are those of this session's LAST API response, and Claude Code
    # drops the five-hour block when its deadline passes (documented: each window may be
    # absent, and is removed at expiry). So a missing or past deadline means this session has
    # had no response since that window closed: its weekly figure predates the current
    # five-hour window and is older than anything a session active in it holds. It is not
    # proof of a very old reading (an hour, or a minute, past the window), only of an OLDER
    # one, which is all the shared file needs: it keeps the last good value and its age, and
    # readers already stop on age (pacekeeper-quota, MAX_AGE). With no fresher competitor such
    # a session used to win every comparison above. Measured 2026-10-15, twice: a session idle since before the 00:15 renewal (a plan
    # change that restarted the counter) kept writing 77% on one machine and 74% on another,
    # hours after the live counter read 8%. The shared file then held a number from the old
    # window, and the restart detection judged the next live reading against it. Such a
    # session still DRAWS its numbers - they are what it has - but writes none of them.
    # THE ONE EXCEPTION IS A RESPONSE THAT JUST ARRIVED. A response a second before the window
    # closes is drawn a second after, with the block already gone (Codex review 2026-10-15:
    # 64.2% withheld while a 64.0% written 32 s earlier stayed published). Every response is
    # appended to the transcript, so a transcript written in the last ten minutes says the
    # reading is that recent; a session idle for hours has a transcript as old as its numbers.
    # Residual, accepted: a local-only entry (a slash command, a `!` shell line) touches the
    # transcript without a response, and lets an old reading through for those ten minutes.
    # THE FILE DATE IS NOT THE DATE OF THE LAST ENTRY. Claude Code rewrites the last line of an
    # idle transcript (`cost-state`, which carries no timestamp) without any new call. Measured
    # 2026-11-01: after the five-hour window closed at 05:20, two idle sessions overwrote the
    # shared file in turn every minute until 08:33 - 22% and 7%, a reading 19 hours old - and
    # every 22 -> 7 passed the restart rule below: the week was moved to 08:34 and read d1/6
    # instead of d2/7, on a counter that never went down. So a recent file date only opens the
    # question, and the answer is the `timestamp` of the last dated entry. Across 400 real
    # transcripts that entry sat at most 2925 bytes from the end, so the last 64 KiB hold it;
    # one that cannot be found or read is not recent, which is the 1.4.8 behaviour.
    if [ "$_rl_nowin" = no ] && ! [ "$five_reset" -gt "$_rl_now" ] 2>/dev/null; then
        _rl_recent=no
        if [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ] && [ -f "$transcript_path" ]; then
            _rl_tage=$(( _rl_now - $(pk_mtime "$transcript_path") ))
            if [ "$_rl_tage" -ge -60 ] 2>/dev/null && [ "$_rl_tage" -le 600 ] 2>/dev/null; then
                # The ENTRY's own `timestamp`, read by jq at the top level of each line. A text
                # search took the last match anywhere, and a tool result carries timestamps of
                # its own (an event, a file) - one dated 30 s ago made an entry 19 hours old
                # look recent (Codex review, 2026-11-01). `fromjson?` skips the first line,
                # which `tail -c` cuts in half, and anything else that is not JSON.
                _rl_lts=$(tail -c 65536 "$transcript_path" 2>/dev/null \
                    | jq -Rr 'fromjson? | objects | .timestamp | strings' 2>/dev/null \
                    | tail -n 1)
                _rl_lts=${_rl_lts%%.*}; _rl_lts=${_rl_lts%Z}
                case "$_rl_lts" in
                    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]) ;;
                    *) _rl_lts="" ;;
                esac
                _rl_lep=""
                [ -n "$_rl_lts" ] && _rl_lep=$(date -j -u -f '%Y-%m-%dT%H:%M:%S' "$_rl_lts" +%s 2>/dev/null \
                                               || date -u -d "${_rl_lts}Z" +%s 2>/dev/null)
                if pk_int "$_rl_lep"; then
                    _rl_tage=$(( _rl_now - _rl_lep ))
                    [ "$_rl_tage" -ge -60 ] 2>/dev/null && [ "$_rl_tage" -le 600 ] 2>/dev/null && _rl_recent=yes
                fi
            fi
        fi
        [ "$_rl_recent" = yes ] || { _rl_write=no; _rl_fresh=no; }
        # A file ordered by response (`resp_ts`, see ULTRA above) is not overwritten by a reading
        # with no block and no response of its own in the last five hours: on Ultra that is a
        # session idle since before a restart, whose old figure a slash command would otherwise
        # publish again. Only without a block: a reading that carries one keeps the 1.4.20 path.
        if [ -z "$five_reset" ]; then
            case "$_rl_old" in *'"resp_ts":'*) _rl_write=no; _rl_fresh=no ;; esac
        fi
        # AND EVEN A RECENT RESPONSE WITH NO FIVE-HOUR WINDOW MAY NOT LOWER a weekly figure
        # already published for the same weekly window. Consumption does not fall inside a
        # window; the one thing that lowers it is a restart, and a restart is only believed from
        # a reading that has a live five-hour window (see the restart block below). A second line
        # of defence for the case above, should the dating ever be fooled again.
        if [ "$_rl_write" = yes ] && [ -n "$_rl_o7p" ] && [ "$_rl_o7r" = "$week_reset" ] \
           && [ "$_wp_int" -lt "$_rl_o7p" ] 2>/dev/null; then
            _rl_write=no; _rl_fresh=no
        fi
    fi
    if [ "$_rl_write" = yes ] && [ "$PK_PUBLISH" != no ] && [ "$_rl_locked" = yes ]; then
        { printf '%s\n' "$_rl_payload" > "$HOME/.claude/rate-limits.json.$$" \
            && mv -f "$HOME/.claude/rate-limits.json.$$" "$HOME/.claude/rate-limits.json"; } 2>/dev/null
    fi
    # Released as soon as the shared file is settled. Everything after this point either
    # writes a per-session file or a file derived from what was just decided.
    _rl_took_lock=$_rl_locked

    # --- WHERE THE WEEKLY COUNTER REALLY STARTED ---
    # The 7-day window and the counter that fills it can have two DIFFERENT origins.
    # Measured 2026-09-01 at 21:13: when Fable 5.1 shipped, the counter jumped from 36% to 1%
    # while `seven_day_resets_at` stayed pinned to Saturday 5 Sep 08:00. Anyone assuming the
    # 100% spreads over 7 days ends up spreading it over three and a half, and the daily balance
    # comes out too generous -> the error goes the PERMISSIVE way, exactly as with freshness
    # above: the quota brake lets you through.
    # So we keep track of the instant the counter really restarted:
    #   - new window (`seven_day_resets_at` changed) -> origin = nominal start, reset - 7d
    #   - same window but the counter DROPPED by 10 points or more -> restart: origin = now
    # The drop is only judged when our snapshot has already won the freshness comparison above
    # (`_rl_write=yes`): a stale sample from another session sees lower numbers and would
    # trigger a restart that never happened.
    # Also only under the lock. A process that lost the comparison was still writing this
    # derived file, and a snapshot that was never good enough to publish is not good
    # enough to change what the next window is measured against.
    # AND ONLY FROM A READING WITH A LIVE FIVE-HOUR WINDOW. One without it is the last call of
    # a session that has been quiet since that window closed (see the freshness exception
    # above): with publication off there is no shared figure to stop it, and its old number,
    # judged against `seen_pct`, reads as a restart (2026-11-01, d1/6 on a counter that never
    # went down). A real restart arrives in a response, and a response carries the window;
    # the one that lands a second before it closes is judged at the next call instead.
    # EXCEPT ON A PLAN THAT HAS NO WINDOW (Ultra, 2026-12-14): there no response ever carries
    # one, and this block would never run again - the origin frozen, a mid-week restart missed,
    # the permissive error. A reading of the ULTRA branch above (no block, a response of its own,
    # newer than the one quota-origin was last written from) enters it as well. The response
    # order matters with publication off, where no shared file arbitrates: without it a session
    # from before a restart would rewrite `seen_pct` high, and the next one low would read as a
    # second restart.
    _qo_rok=yes
    if [ "$_rl_nowin" != no ] && [ -f "$HOME/.claude/quota-origin" ]; then
        _qo_rl=""; { read -r _qo_rl < "$HOME/.claude/quota-origin"; } 2>/dev/null || _qo_rl=""
        case "$_qo_rl" in
            *'"resp_ts":'*) _qo_rr=${_qo_rl#*\"resp_ts\":}; _qo_rr=${_qo_rr%%[,\}]*}
                            pk_int "$_qo_rr" && [ "$_rl_respms" -lt "$_qo_rr" ] 2>/dev/null && _qo_rok=no ;;
        esac
    fi
    if [ "$_rl_write" = yes ] && [ "$_rl_fresh" = yes ] && [ "$_rl_locked" = yes ] \
       && { [ "$five_reset" -gt "$_rl_now" ] 2>/dev/null || { [ "$_rl_nowin" != no ] && [ "$_qo_rok" = yes ]; }; } \
       && [ -n "$week_reset" ] && [ "$week_reset" != "null" ] && [ -n "$_wp_int" ]; then
        _qo_origin=""; _qo_line=""; _qo_seen=""
        [ -f "$HOME/.claude/quota-origin" ] &&
            { read -r _qo_line < "$HOME/.claude/quota-origin" 2>/dev/null || _qo_line=""; }
        if [ -n "$_qo_line" ] && [ "${_qo_line#*\"week_reset\":}" != "$_qo_line" ]; then
            _qo_w=${_qo_line#*\"week_reset\":}; _qo_w=${_qo_w%%,*}
            _qo_t=${_qo_line#*\"origin_ts\":}; _qo_t=${_qo_t%%,*}
            _qo_s=${_qo_line#*\"seen_pct\":\"}; _qo_s=${_qo_s%%\"*}; _qo_s=${_qo_s%%.*}
            if [ "$_qo_w" = "$week_reset" ]; then
                _qo_origin=$_qo_t
                _qo_seen=$_qo_s
            fi
        fi
        # WHICH EARLIER READING THE DROP IS JUDGED AGAINST.
        # The shared snapshot first, because it is arbitrated for freshness across every open
        # session. But `rate-limits.json` is only written when PUBLISH_STATE=yes (see the
        # publish guard above), so with publication off `$_rl_o7p` is empty on EVERY redraw and
        # the drop could never be seen at all: the headline feature - noticing a counter that
        # restarted mid-window - was silently off for anyone who answered "no" to the install
        # question, which is the default answer. Measured 2026-09-03: two renders, 40% then 2%,
        # same `seven_day_resets_at`. With publication on: `d1/4 ... today still 23.0%`. With it
        # off: `d4/7 ... today still 55.1%` - the window still believed to be seven days long,
        # and the daily balance more than twice what it should be. It errs the PERMISSIVE way,
        # which is the one direction this program says it will never err in.
        # So fall back to `seen_pct`, the reading THIS machine wrote last: it is already in
        # quota-origin, already tied to a `week_reset` that has just been checked to match, and
        # it discloses nothing new - which is what makes it usable while publication is off.
        # HONEST ABOUT THE LIMIT: with publication off there is no freshness arbitration, so an
        # idle session can write a high `seen_pct` after a live one wrote a low one, and the next
        # render then reads a drop that never happened. That mistake SHORTENS the window and
        # tightens the daily share, which is the conservative direction - the same trade the
        # ten-point threshold already accepts.
        # AND THE NEWER OF THE TWO WINS. Both readings carry a `stamp`; with publication off the
        # shared file can be days old (left from when it was on) while quota-origin was written
        # a minute ago. Judging against the older one fakes a drop, and with an announcement in
        # between it backdated a restart already rejected (Codex review, 2026-10-15). A stamp
        # that is missing or not a number is unknown, never "old": with both unknown the shared
        # file keeps its precedence, as before.
        _qo_prev=""; _qo_pstamp=""; _qo_shst=""; _qo_ownst=""
        case "$_rl_old" in *'"stamp":'*) _qo_shst=${_rl_old#*\"stamp\":}; _qo_shst=${_qo_shst%%[,\}]*} ;; esac
        case "$_qo_shst" in ''|*[!0-9]*) _qo_shst="" ;; esac
        case "$_qo_line" in *'"stamp":'*) _qo_ownst=${_qo_line#*\"stamp\":}; _qo_ownst=${_qo_ownst%%[,\}]*} ;; esac
        case "$_qo_ownst" in ''|*[!0-9]*) _qo_ownst="" ;; esac
        # A SHARED READING WITH NO FIVE-HOUR WINDOW IS NO YARDSTICK EITHER. It was published
        # without passing through this block (which it may not enter), so its stamp says nothing
        # about what this block has judged: taken as the previous reading, a 20% published from
        # a response just past its window, after the instant of RESET_AT_RENEWAL, made the next
        # live reading look like the second one after that instant, and the announcement was
        # never judged at all (Codex review, 2026-11-01). `seen_pct` is then the yardstick.
        # "No window" means none that was LIVE when it was written: missing, or a deadline not
        # later than the reading's own stamp (the block can arrive already past). With no stamp
        # to compare, a deadline that is present is taken as live, as before.
        _qo_sh5live=no
        if [ -n "$_rl_o5" ]; then
            if [ -z "$_qo_shst" ] || [ "$_rl_o5" -gt "$_qo_shst" ] 2>/dev/null; then _qo_sh5live=yes; fi
        fi
        if [ -n "$_rl_o7p" ] && [ "$_rl_o7r" = "$week_reset" ] && [ "$_qo_sh5live" = yes ] \
           && { [ -z "$_qo_seen" ] || [ -z "$_qo_ownst" ] \
                || { [ -n "$_qo_shst" ] && [ "$_qo_shst" -ge "$_qo_ownst" ]; }; }; then
            _qo_prev=$_rl_o7p; _qo_pstamp=$_qo_shst
        elif [ -n "$_qo_seen" ]; then
            _qo_prev=$_qo_seen; _qo_pstamp=$_qo_ownst
        fi
        _qo_base=${_qo_origin:-$(( week_reset - 604800 ))}   # the origin known before this reading
        if [ -z "$_qo_origin" ]; then
            _qo_origin=$(( week_reset - 604800 ))          # finestra nuova: origine nominale
        # A RESTART LEAVES THE COUNTER NEAR ZERO -- A DROP ALONE IS NOT ONE.
        # The drop test was written from the Fable 5.1 event (36% -> 1%), where the counter
        # really had gone back to the start. It says nothing about where the counter LANDED,
        # so any fall of ten points qualified. Measured 2026-09-11 at 00:10: the figure fell
        # from 82% to 72% at an unchanged deadline, this branch declared a restart, and the
        # origin moved to `now` -- leaving a counter "just restarted" that read 72% six
        # minutes later, which is self-contradictory on its face. The window shrank from 7
        # days to 2, `d6/7 (today still 13.7%)` became `d1/2 (today over by 22.0%)`, and
        # `quota-semaforo` turned RED and would have denied every launch of the night on a
        # figure that was never true.
        # So the landing point has to be low as well. 15% is deliberately loose: a real
        # restart lands at 0-2% (1% in the measured case), and the extra headroom covers a
        # window that restarts while a request is already in flight. Above it, a drop is the
        # server correcting its own number -- good news, and the nominal window still holds.
        # KNOWN LIMIT, raised by an adversarial review and kept on purpose. A genuine restart
        # whose FIRST sample already reads above 15% is taken for a correction and the nominal
        # window is kept, which is permissive. It takes all three at once: a restart at an
        # unchanged deadline, no render on this machine in between, and the missing usage spent
        # elsewhere -- the quota is per account, this status line is per machine. It cannot be
        # settled from the payload: `used_percentage` and `resets_at` are all it carries, with
        # no identity for the window itself (checked against claude-code 2.1.268).
        # The reviewer's alternative -- publish nothing in the ambiguous case and let readers
        # fail closed -- is worse, and it is worse on the case that actually happened: it is the
        # RED of 2026-09-11 under another name, denying a night of launches on an account that
        # was 13.7 points UNDER its own average. An unresolvable ambiguity is traded, not fixed;
        # this trade favours the measured case over the conjectured one.
        elif [ -n "$_qo_prev" ] && [ $(( _qo_prev - _wp_int )) -ge 10 ] 2>/dev/null \
             && [ "$_wp_int" -le 15 ] 2>/dev/null; then
            _qo_origin=$_rl_now                            # ripartenza a meta' finestra
            # WITH NO FIVE-HOUR WINDOW the reading carries the response it came from, and the
            # counter had restarted BEFORE that response read it low: dated there, not at the
            # redraw that noticed it, which can come much later (2026-12-14: the switch to
            # Ultra at 04:28 was first judged at 06:01, and the pace read 1.2 points worse than
            # it was). Still the stingy end of the interval: the restart is somewhere after the
            # previous reading and before this response, and this is the later of the two.
            # Bounded both ways (Codex review 2026-12-14): only a response at most ten minutes
            # old (`new`), so a transcript that lags or belongs elsewhere can lengthen the
            # window by minutes at worst; and only after a previous reading with a stamp, so
            # a record without one can never rewind an origin already known.
            if [ "$_rl_nowin" = new ] && pk_int "${_rl_resp:-}" && [ "$_rl_resp" -le "$_rl_now" ] \
               && [ -n "$_qo_pstamp" ] && [ "$_rl_resp" -gt "$_qo_pstamp" ] \
               && [ "$_rl_resp" -gt "$_qo_base" ] 2>/dev/null; then
                _qo_origin=$_rl_resp
            fi
        fi
        # --- AN ANNOUNCED RESTART IS DATED AT ITS INSTANT, AND ONLY IF THE COUNTER CONFIRMS IT ---
        # RESET_AT_RENEWAL is a forecast written by a person; the counter is the server. The
        # forecast is judged ONCE, at the first reading after its instant (the previous reading
        # is older than the instant, or its time is unknown, or there is none), and it is
        # accepted only when the counter bears it out: it went DOWN across the instant - by
        # ANY amount. WHY NOT THE DROP RULE'S TEN POINTS: one reading before and one after
        # cannot tell a restart seen late (25% -> 0% -> 20% by the next reading, a 5-point
        # drop) from a small server correction on an unchanged plan (42% -> 41%). Refusing the
        # first misses a restart, and a missed restart is PERMISSIVE (the days before it keep
        # budget the old counter already spent); accepting the second shortens a window that
        # did not restart, which is STINGY. Both were raised by Codex on 2026-10-15; with an
        # announcement on record the error is put on the stingy side, as everywhere here. With no
        # previous reading to compare, or one of unknown time, the counter must sit at or under
        # the 15% landing bar. NOT the landing bar when a drop is visible: a machine that sees
        # the restart late sees a counter that has been climbing since (Codex review: 90% before,
        # 20% at the first reading after - a real restart, refused forever by the bar alone).
        # Two measured failures, both 2026-10-15, both on the same announcement:
        #   - SEEN LATE. The counter restarted at the 00:15 renewal (a plan change); one Mac
        #     drew nothing between 19:17 the day before and 10:53, set the origin at 10:53 and
        #     read d1/2, while the Mac that had been on at 00:15 read d2/3. The restart happened
        #     somewhere between the two readings, and the announcement says where.
        #   - NOT HAPPENED. A second account on the same Mac carried the same line, its plan
        #     had NOT changed, and its counter read 41% after the instant. Taken on trust the
        #     line made its window start that morning: a daily share of 24% instead of 14.3%,
        #     the permissive way. A counter at 41% says the restart did not happen.
        # KNOWN LIMIT, unchanged: "the newer reading wins" means a stale shared file no longer
        # rescues a restart whose first sample read above the landing bar (19%) and whose next
        # one read lower (10%) - a counter falling after a restart, which only a correction
        # does. That case is the drop rule's documented limit above; it was recovered before
        # only by judging against a file days old, the same mistake that revived announcements.
        # NEVER EARLIER THAN AN ORIGIN ALREADY KNOWN: a stale shared reading (rate-limits.json
        # left behind with publication off) can fake a drop, and backdating past a restart
        # already on record would lengthen the window (found by a Codex review, 2026-10-15).
        # Once accepted, the instant is written into quota-origin like any detected restart,
        # so every later render - and the spend guard - reads it from there.
        _qo_ra=$(pk_reset_at_ep)
        # A reading of the ULTRA branch confirms an announcement only from a response given
        # AFTER the announced instant: one from before it observed nothing (Codex, round 2).
        if [ "$_rl_nowin" != no ] && ! [ "${_rl_resp:-0}" -ge "${_qo_ra:-0}" ] 2>/dev/null; then _qo_ra=""; fi
        if [ -n "$_qo_ra" ] && [ "$_qo_ra" -le "$_rl_now" ] 2>/dev/null \
           && [ "$_qo_ra" -gt "$_qo_base" ] 2>/dev/null \
           && [ "$_qo_ra" -lt "$week_reset" ] 2>/dev/null \
           && { [ -z "$_qo_pstamp" ] || [ "$_qo_pstamp" -lt "$_qo_ra" ] 2>/dev/null; } \
           && { { [ -n "$_qo_prev" ] && [ "$_wp_int" -lt "$_qo_prev" ] 2>/dev/null; } \
                || { { [ -z "$_qo_prev" ] || [ -z "$_qo_pstamp" ]; } && [ "$_wp_int" -le 15 ] 2>/dev/null; }; }; then
            _qo_origin=$_qo_ra
        fi
        # Per-process temporary name: two redraws landing together must not share one.
        { printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"%s","stamp":%s%s}\n' \
            "$_qo_origin" "$week_reset" "$_wp_int" "$_rl_now" "$_rl_rfield" \
            > "$HOME/.claude/quota-origin.tmp.$$" \
            && mv -f "$HOME/.claude/quota-origin.tmp.$$" "$HOME/.claude/quota-origin"; } 2>/dev/null
    fi

    # THE LOCK IS RELEASED HERE, at the end of the whole shared-state transaction, and
    # not one line earlier. Releasing it before this block meant `quota-origin` demanded
    # a lock that had just been given up, so it was NEVER written and every shortened
    # window silently reverted to looking like seven days - the one thing this program
    # exists to notice. Found on the fifth review; the parallel test that came before it
    # checked the shared file and never looked at this one.
    pk_unlock
fi

# --- Persisting CONTEXT SATURATION, per session ---
# Same reason as the rate limits: Claude Code passes `context_window.used_percentage` to THIS
# process only, on stdin. A guard that has to decide "can I start another agent with the context
# that is left?" has no other way of knowing.
# UNLIKE the rate limits, context is PER SESSION, not per account: two open sessions mean two
# status lines writing, and a single shared file would be overwritten back and forth, giving each
# of them the other one's number. So we write one file per session, keyed on the id inside the
# transcript filename.
# We write ONLY when the data is really there: a file with 0 in it would be read as "empty
# context" rather than "I do not know", and that is exactly the wrong way round to be wrong.
if [ "$PK_PUBLISH" != no ] && [ "$PK_CAN_WRITE" = yes ] && [ -n "$transcript_path" ] \
   && [ "$transcript_path" != "null" ] && [ "$ctx_pct" -gt 0 ] 2>/dev/null; then
    _cu_dir="$HOME/.claude/context-usage"
    [ -d "$_cu_dir" ] || mkdir -p "$_cu_dir" 2>/dev/null
    _cu_sid=${transcript_path##*/}; _cu_sid=${_cu_sid%.jsonl}
    { printf '{"stamp":%s,"session_id":"%s","used_pct":%s,"transcript":"%s"}\n' \
        "$(date +%s)" "$(pk_json_escape "$_cu_sid")" "$ctx_pct" "$(pk_json_escape "$transcript_path")" \
        > "$_cu_dir/$_cu_sid.json.$$" \
        && mv -f "$_cu_dir/$_cu_sid.json.$$" "$_cu_dir/$_cu_sid.json"; } 2>/dev/null
fi

# The reset times (Unix timestamps) come from the single read at the top of the script.
# Current time and local midnight in the SAME call to date: they are needed by the billing
# countdown, and taking them separately would cost one more fork on every refresh.
IFS=' ' read -r now _h_now _m_now _s_now <<< "$(date '+%s %H %M %S')"
# 10# forces base ten: "08" and "09" do not exist in octal and would break the arithmetic.
midnight_ts=$(( now - (10#$_h_now * 3600 + 10#$_m_now * 60 + 10#$_s_now) ))

# Format seconds -> "3h 12m", or "12m"
fmt_hm() {
    local s=$1 h m
    [ "$s" -lt 0 ] && s=0
    h=$(( s / 3600 )); m=$(( (s % 3600) / 60 ))
    if [ "$h" -gt 0 ] && [ "$m" -gt 0 ]; then printf '%dh %dm' "$h" "$m"
    elif [ "$h" -gt 0 ]; then printf '%dh' "$h"
    else printf '%dm' "$m"; fi
}

# Format seconds -> "4d 6h", or hours and minutes when less than a day is left
fmt_dh() {
    local s=$1 d h
    [ "$s" -lt 0 ] && s=0
    d=$(( s / 86400 )); h=$(( (s % 86400) / 3600 ))
    if [ "$d" -gt 0 ]; then printf '%d%s %dh' "$d" "$T_DAY" "$h"; else fmt_hm "$s"; fi
}

# Turn the colour code (R/O/G) into the matching ANSI sequence
pick_color() {
    case "$1" in
        R) printf '%s' "$RED" ;;
        O) printf '%s' "$ORANGE" ;;
        # Two warnings that must not look alike. A: running too fast, the expensive
        # direction. Y: running too slow, which is only a nudge. Amber is true-colour so
        # it cannot be confused with the terminal's yellow sitting next to it.
        A) printf '%s' "$GIT_ORANGE" ;;
        Y) printf '%s' "$ORANGE" ;;
        *) printf '%s' "$GIT_GREEN" ;;
    esac
}

# --- THE FIVE-HOUR READING IS SHARED BETWEEN EVERY SESSION ---
# Asked for by Ema on 2026-09-05, and this is the answer he preferred rather than the
# fallback he offered: not "show the parenthesis only in the most recent session", but
# EVERY session showing the freshest number any of them has seen.
#
# THE PROBLEM. Claude Code hands each session its OWN snapshot of the rate limits, taken
# at THAT session's last API call. A terminal left alone for forty minutes redraws a
# forty-minute-old percentage, so the same account shows a different `(-12m)` in every
# window, and the oldest session is the most wrong.
#
# WHY THIS IS SOUND, and it rests on one fact rather than on a clock: WITHIN ONE WINDOW
# CONSUMPTION CANNOT FALL. So among snapshots that name the same `five_hour_resets_at`,
# the HIGHEST percentage is necessarily the most recent one. No timestamps to compare, no
# daemon, no clock skew to reason about - the ordering is in the data.
#
# So each session publishes its snapshot to the shared file (above, under a lock), and
# here each session ADOPTS the shared value whenever it is ahead of its own. An idle
# terminal shows what the working one has just seen.
#
# WHAT THIS HONESTLY IS NOT: the true current consumption. It is the freshest reading
# ANY session has been handed. With every session idle, everybody agrees on the same
# slightly old number - which is still strictly better than everybody disagreeing, and is
# the best obtainable: nothing on this machine knows the account's usage except through a
# snapshot handed to some session.
#
# The COUNTDOWN is unaffected either way: `five_reset` is a wall-clock deadline shared by
# the whole account, so the pace keeps moving correctly even while a percentage sits still.
if [ -n "$five_reset" ] && [ "$five_reset" != "null" ] \
   && [ -f "$HOME/.claude/rate-limits.json" ]; then
    _sh_line=""
    read -r _sh_line < "$HOME/.claude/rate-limits.json" 2>/dev/null || _sh_line=""
    if [ -n "$_sh_line" ] && [ "${_sh_line#*\"five_hour_resets_at\":\"}" != "$_sh_line" ]; then
        _sh_r=${_sh_line#*\"five_hour_resets_at\":\"}; _sh_r=${_sh_r%%\"*}
        _sh_p=${_sh_line#*\"five_hour_used_pct\":\"}; _sh_p=${_sh_p%%\"*}
        # Someone else's file. Both fields are validated before either is believed, and a
        # window that does not match ours is simply not ours to learn from.
        if pk_pct "$_sh_p" && [ "$_sh_r" = "$five_reset" ] 2>/dev/null; then
            if [ -z "$five_pct" ]; then
                five_pct=$_sh_p
            elif awk -v a="$five_pct" -v b="$_sh_p" 'BEGIN{ exit !(b > a) }'; then
                five_pct=$_sh_p
            fi
        fi
    fi
fi

# --- AND WITH NO FIVE-HOUR WINDOW, THE WEEKLY READING IS SHARED THE SAME WAY ---
# Ema, 2026-12-14: «su alcune sessioni di ste ci sono delle versioni di pacekeeper vecchie».
# They were the same script; what was old was the PAYLOAD. Two sessions idle since the day
# before kept being handed their last reading (58% and 81%) while the account stood at 9%,
# and the block above, keyed on the five-hour deadline, never ran for them: on Ultra there
# is no such deadline. The ordering cannot be "highest wins" here either - a weekly counter
# can restart at an unchanged deadline (the switch to Ultra did, 95 -> 0) - so it is the
# one the publication already uses: the reading from the NEWER MODEL RESPONSE wins. The
# shared file carries `resp_ts` on every no-window reading; this session's response is the
# one read above (`_rl_resp`, with milliseconds). Same weekly deadline only: a reading of
# another week is not ours to learn from. Only the drawing changes: the restart detection,
# the publication and quota-origin above have already judged this session's own reading.
if [ -z "$five_reset" ] && [ -n "${week_pct:-}" ] && [ -n "${week_reset:-}" ] \
   && [ -f "$HOME/.claude/rate-limits.json" ]; then
    _sw_line=""
    read -r _sw_line < "$HOME/.claude/rate-limits.json" 2>/dev/null || _sw_line=""
    case "$_sw_line" in
        *'"five_hour_resets_at":""'*'"resp_ts":'*)
            _sw_p=${_sw_line#*\"seven_day_used_pct\":\"}; _sw_p=${_sw_p%%\"*}
            _sw_r=${_sw_line#*\"seven_day_resets_at\":\"}; _sw_r=${_sw_r%%\"*}
            _sw_t=${_sw_line#*\"resp_ts\":}; _sw_t=${_sw_t%%[,\}]*}
            _sw_own=""
            pk_int "${_rl_resp:-}" && _sw_own=$(( _rl_resp * 1000 + 10#${_rl_rms:-000} ))
            if pk_pct "$_sw_p" && pk_int "$_sw_t" && [ "$_sw_r" = "$week_reset" ] \
               && { [ -z "$_sw_own" ] || [ "$_sw_t" -gt "$_sw_own" ]; } 2>/dev/null; then
                week_pct=$_sw_p
            fi
            ;;
    esac
fi

# The 5-hour block
# THE COUNTDOWN DOES NOT DEPEND ON THE PERCENTAGE, and that is the whole point of the
# shape of this block. The two facts arrive in the same payload but they fail apart: a
# percentage this program cannot read used to take the reset time down with it, so the
# line went silent precisely when the answer it was hiding - "how long until it lifts" -
# was the only one being asked. Whatever is readable is drawn.
five_block=""
if [ -n "$five_pct" ]; then
    # A single awk for the remaining percentage plus the colour code
    IFS=' ' read -r five_left five_col <<EOF
$(awk -v p="$five_pct" 'BEGIN{ v=100-p; if (v<0) v=0; printf "%.0f %s", v, (v<=10?"R":(v<=25?"O":"G")) }')
EOF
    fc=$(pick_color "$five_col")
    five_block="${GRAY}5h ${fc}${T_LEFT} ${five_left}%${GRAY}"
fi
if [ -n "$five_reset" ] && [ "$five_reset" != "null" ]; then
    if [ -n "$five_block" ]; then
        five_block="${five_block} · ${T_RESETS} $(fmt_hm $(( five_reset - now )))"
    else
        five_block="${GRAY}5h ${T_RESETS} $(fmt_hm $(( five_reset - now )))"
    fi
fi

# --- The five-hour PACE ---
# WHAT THE NUMBER IS, in one sentence: how much sooner (+) or later (-) the quota runs out
# than the window reopens. Both facts are already on the line, and neither of them answers
# the question actually being asked, which is "am I going too fast".
#
#   quota left, expressed as window time  =  18000s * (100 - used%) / 100
#   pace                                  =  time to the reset  -  that
#
# +4m  : the quota dies four minutes before the pump reopens - a shade too fast.
# -2h  : two hours' worth of quota will expire unused - room to push.
#  0   : the two run out together. Nothing to do.
#
# It behaves at the edges, which is why this shape was chosen over comparing percentages:
# at the top of a fresh window (300 min left, 100% in hand) it reads 0, not "you are
# behind"; half an hour in with nothing spent it reads -30m, which is exactly the half
# hour of window that went by unused.
#
# THE BANDS ARE ASYMMETRIC ON PURPOSE. Being blocked costs more than leaving quota on the
# table, so the strict side is the fast one: green stops at +15m, and only stretches to
# -45m the other way.
five_pace=""
if [ -n "$five_pct" ] && [ -n "$five_reset" ] && [ "$five_reset" != "null" ]; then
    IFS=' ' read -r _fp_sec _fp_col <<EOF
$(awk -v used="$five_pct" -v left="$(( five_reset - now ))" 'BEGIN{
    win = 18000
    if (left < 0) left = 0
    if (left > win) left = win          # a reset further out than the window is not one
    rem = 100 - used
    if (rem < 0) rem = 0
    if (rem > 100) rem = 100
    x = left - win * rem / 100
    # Rounded to the minute, not truncated: the display shows minutes, and 3m59s printed
    # as "3m" is off by a whole unit of the only unit anybody reads here.
    x = int(x / 60 + (x >= 0 ? 0.5 : -0.5)) * 60
    printf "%d %s", x, (x > 2700 ? "R" : (x > 900 ? "A" : (x >= -2700 ? "G" : "Y")))
}')
EOF
    if [ -n "$_fp_sec" ]; then
        _fp_c=$(pick_color "$_fp_col")
        # Under a minute either way there is no sign to give: "-0m" on a window that has
        # just opened reads as a warning, and it is the opposite of one.
        if [ "$_fp_sec" -lt 60 ] 2>/dev/null && [ "$_fp_sec" -gt -60 ] 2>/dev/null; then
            five_pace=" ${_fp_c}(0m)${GRAY}"
        elif [ "$_fp_sec" -lt 0 ] 2>/dev/null; then
            five_pace=" ${_fp_c}(-$(fmt_hm $(( - _fp_sec ))))${GRAY}"
        else
            five_pace=" ${_fp_c}(+$(fmt_hm "$_fp_sec"))${GRAY}"
        fi
        five_block="${five_block}${five_pace}"
    fi
fi

# The 7-day block, plus the sustainable daily pace
week_block=""
if [ -n "$week_pct" ]; then
    has_wreset=false
    week_rem=-1
    if [ -n "$week_reset" ] && [ "$week_reset" != "null" ]; then
        week_rem=$(( week_reset - now ))
        # A window whose deadline has passed says nothing about a pace: the counter is
        # about to be replaced by a new one and the day index would read 0/7, a value
        # that then got published and accepted by readers as if it meant something.
        # Better to show the remaining percentage alone until a fresh window arrives.
        if [ "$week_rem" -gt 0 ]; then
            has_wreset=true
        fi
    fi

    # How many days the 100% in hand REALLY has to cover. Normally 7, but after a mid-window
    # restart of the counter (see "WHERE THE WEEKLY COUNTER REALLY STARTED" above) it is fewer:
    # the counter is at zero and the deadline is not. With no file, fall back to 7.
    week_span=604800
    if [ -f "$HOME/.claude/quota-origin" ]; then
        read -r _qc_line < "$HOME/.claude/quota-origin" 2>/dev/null || _qc_line=""
        if [ -n "$_qc_line" ] && [ "${_qc_line#*\"week_reset\":}" != "$_qc_line" ]; then
            _qc_w=${_qc_line#*\"week_reset\":}; _qc_w=${_qc_w%%,*}
            _qc_t=${_qc_line#*\"origin_ts\":}; _qc_t=${_qc_t%%,*}
            if [ "$_qc_w" = "$week_reset" ] && [ "$_qc_t" -gt 0 ] 2>/dev/null; then
                week_span=$(( week_reset - _qc_t ))
                [ "$week_span" -lt 3600 ] && week_span=3600
                [ "$week_span" -gt 604800 ] && week_span=604800
            fi
        fi
    fi

    # --- THE FRACTION OF A POINT, ON A PLAN WITH NO FIVE-HOUR WINDOW ---
    # The weekly figure arrives in whole points. On Max 5x a point went by about twice an hour
    # of steady work; on Ultra a point is twice the work (measured 2026-12-14: $26 of API-priced
    # tokens per point against $13, 94 points against 5), so it moves half as often, and right
    # before a step the line believes you almost a point behind where you are - over an hour of
    # the week. Ema, 2026-12-14: an estimated fraction, marked as one (the "~").
    # HOW: the readings log of this machine says when each whole point FIRST appeared in this
    # window. The pace of the recent steps (all the points gained in the six hours before the
    # current one, at least two of them) says how long a point takes; the time since the
    # current point appeared, over that, is the fraction - capped at 0.9, because a point that
    # has not stepped yet is not the next one.  And none once the next step is more than half a step
    # overdue: the pace has changed (a night, a pause), and the recent one says nothing. No estimate at all when the log is behind or
    # ahead of this reading, when there are too few steps, or when the figure already carries
    # a fraction of its own. ONLY without a five-hour block: on Max the line stays the 1.4.20
    # one, figure for figure.
    # It errs the stingy way by construction: it can only ADD to the measured figure.
    week_pct_meas=$week_pct; week_est=""
    if [ -z "$five_pct" ] && [ -z "$five_reset" ] && [ "$has_wreset" = true ] \
       && [ -f "$HOME/.claude/quota-readings.log" ]; then
        case "$week_pct" in
            *.*[1-9]*) ;;
            *)
                _we_iso=$(pk_date "$week_reset" '+%Y-%m-%dT%H:%M%z')
                week_est=$(tail -n 400 "$HOME/.claude/quota-readings.log" 2>/dev/null | LC_ALL=C awk \
                    -v key="week_resets=$_we_iso" -v now="$now" -v org="$(( week_reset - week_span ))" -v n="${week_pct%%.*}" '
                    function ep(s,   y, mo, d, yy, era, yoe, mp, doy, doe, off) {
                        y = substr(s, 1, 4) + 0; mo = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
                        yy = y - (mo <= 2 ? 1 : 0); era = int(yy / 400); yoe = yy - era * 400
                        mp = (mo > 2 ? mo - 3 : mo + 9); doy = int((153 * mp + 2) / 5) + d - 1
                        doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
                        off = (substr(s, 21, 2) * 3600 + substr(s, 23, 2) * 60) * (substr(s, 20, 1) == "-" ? -1 : 1)
                        return (era * 146097 + doe - 719468) * 86400 + substr(s, 12, 2) * 3600 + substr(s, 15, 2) * 60 + substr(s, 18, 2) - off
                    }
                    index($0, key) {
                        if (!match($0, / week=[0-9]+%/)) next
                        v = substr($0, RSTART + 6, RLENGTH - 7) + 0; t = ep($1)
                        if (t < org || t > now) next
                        if (!seen || v > maxv) { ft[v] = t; maxv = v; seen = 1 }
                    }
                    END {
                        if (seen && maxv > n) exit            # the log is ahead: this reading is the old one
                        tn = ((n in ft) ? ft[n] : now)
                        best = ""
                        for (v in ft) if (v + 0 < n && ft[v] >= tn - 21600 && (best == "" || ft[v] < ft[best])) best = v
                        if (best == "" || n - best < 2) exit
                        step = (tn - ft[best]) / (n - best); if (step <= 0) exit
                        if (now - tn > 1.5 * step) exit         # the pace stopped: idle, or slower
                        f = (now - tn) / step; if (f > 0.9) f = 0.9
                        if (f < 0.05) exit
                        printf "%.1f", n + f
                    }')
                ;;
        esac
    fi
    [ -n "$week_est" ] && week_pct=$week_est

    # --- A RESTART ANNOUNCED IN ADVANCE ---
    # `RESET_AT_RENEWAL=2026-10-15` in subscription.conf says: at the renewal of that day the
    # weekly counter goes back to zero while `seven_day_resets_at` stays where it is. A plan
    # change does that - measured 2026-09-03 (Max 20x -> 5x at the billing instant, 66% -> 0%)
    # and 2026-09-15 (5x -> 20x, restarted at 00:27), and reported by others for downgrades in
    # October 2026. The detection above only sees the restart AFTER it has happened, so for the
    # days before it the 100% in hand was spread over the full seven when it really has to last
    # only until the renewal: `d3/7 ... of 14.3%` on a window that ends after 4d16h. That errs
    # the STINGY way, which is why it went unnoticed - the cost is allowance thrown away at the
    # reset, a third of it on 2026-09-03.
    # So, with the line present and its instant inside the current window:
    #   before the instant -> the window ENDS there: span = origin -> renewal, and the time
    #                         left counts down to the renewal, not to the nominal reset;
    #   after the instant  -> nothing here. Whether the restart HAPPENED is the counter's
    #                         call, judged once by the detection above ("AN ANNOUNCED RESTART
    #                         IS DATED AT ITS INSTANT"), which writes the instant into
    #                         quota-origin when the counter confirms it. Applying the line on
    #                         trust after the instant gave a 41% account a 24% daily share
    #                         instead of 14.3% (2026-10-15): its plan had not changed.
    # WHY A DATE AND NOT A YES. A plain renewal on the same plan is not known to restart the
    # counter - the only report found says it does not (claude-code issue 42853, April 2026) -
    # so a standing "yes" would shorten every month, the PERMISSIVE way: the line would hand
    # out the whole allowance before the renewal and leave nothing for the days after it. A
    # date stops applying by itself once its window is gone.
    # The time of day is RENEWAL_TIME, the billing instant; without it, midnight.
    if [ "$has_wreset" = true ] && [ -n "$PK_RESET_AT" ]; then
        _ra_ep=$(pk_reset_at_ep)
        _ra_origin=$(( week_reset - week_span ))
        if [ -n "$_ra_ep" ] && [ "$_ra_ep" -gt "$_ra_origin" ] 2>/dev/null \
           && [ "$_ra_ep" -lt "$week_reset" ]; then
            if [ "$now" -lt "$_ra_ep" ]; then
                week_span=$(( _ra_ep - _ra_origin ))
                week_rem=$(( _ra_ep - now ))
                [ "$week_span" -lt 3600 ] && week_span=3600
            fi
        fi
    fi

    # --- Every weekly-window calculation in one awk ---
    # LC_ALL=C, not LC_NUMERIC=C: if the environment exports LC_ALL (it_IT.UTF-8 here) that
    # wins over LC_NUMERIC, and `printf "%.1f"` produces "7,0" instead of "7.0". The separator
    # substitution further down would find no dot at all and the comma would survive even in
    # English. Measured 2026-09-03.
    # The balance for the current "CC day": the day does not run midnight to midnight but from
    # one reset to the next (08:00 -> 08:00, say), because that is the boundary Claude Code
    # actually enforces. Daily share: 100/G, where G is the number of days the 100% really has
    # to cover (7 normally, fewer after a restart).
    # Cumulative budget spendable by the end of today without eating into the quota of the full
    # days that come after today:
    #     allowed = 100 - (100/G) * (full days after today)
    # Balance = allowed - consumed:
    #     positive -> percentage still available today
    #     negative -> how much has already been borrowed (repaid by the days that follow)
    IFS=' ' read -r week_left week_col day_idx balance over week_days week_share <<EOF
$(LC_ALL=C awk -v p="$week_pct" -v s="$week_rem" -v span="$week_span" -v dsep="$T_DECSEP" 'BEGIN{
    v = 100 - p; if (v < 0) v = 0;
    col = (v <= 10 ? "R" : (v <= 25 ? "O" : "G"));
    if (s < 0) { printf "%.0f %s 0 0 0 7 0", v, col; exit }
    g = span / 86400;
    G = int(g); if (g > G) G++;           # giorni che il 100% deve coprire, per eccesso
    if (G < 1) G = 1; if (G > 7) G = 7;
    d = s / 86400;
    n = int(d); if (d > n) n++;           # whole days left before the reset, rounded up
    # AT THE EXACT INSTANT OF THE RESET s is 0, so n is 0 and `G - n + 1` produced day
    # 8 of 7 - a number that cannot exist, and that the spend guard reads. A window with
    # no time left in it is the LAST day, not one past it. Measured 2026-09-03.
    if (n < 1) n = 1;
    if (n > G) n = G;
    idx = G - n + 1; if (idx < 1) idx = 1; if (idx > G) idx = G;
    after = n - 1; if (after < 0) after = 0;   # giorni pieni dopo oggi
    # THE SHARE OF A FULL DAY FOLLOWS THE CLOCK, NOT THE BUCKET COUNT. `G` is rounded UP, so a
    # window of 4d7h left after a restart at 00:27 becomes five buckets of 20% - and the first
    # bucket, seven and a half hours long, is granted the share of a whole day. (No apostrophe
    # in here: this awk program lives inside single quotes.) Measured 2026-09-15
    # at 14:09 after a Max 5x -> Max 20x upgrade at 00:27: `today still 10.0%` where the
    # time-proportional figure is +0.5%, ten points in the PERMISSIVE direction, on the same
    # line as a `+17h 22m` pace saying the opposite. The pace was cured of exactly this rounding
    # on 2026-09-05 (022b66a); this is the other half of that repair. For a full window
    # 100*86400/604800 == 100/7, byte-identical to before; `G` still names the buckets (d2/5),
    # only the share per full day now comes from the seconds. `after` is 0 whenever span < 1d
    # (then G = n = 1), so a tiny span cannot blow the share up into the balance.
    share = 100 * 86400 / span;
    bal = (100 - share * after) - p;
    txt = sprintf("%.1f", (bal < 0 ? -bal : bal)); sub(/\./, dsep, txt);
    # The share of one full day travels out too, so the bracket can say what the balance is
    # measured against: 14.3% in a full week, 23.2% after a restart that left 4d7h. Without
    # it the same `today still 7.8%` reads as a seventh whether the window is 7 days or 4.
    shtxt = sprintf("%.1f", share); sub(/\./, dsep, shtxt);
    printf "%.0f %s %d %s %d %d %s", v, col, idx, txt, (bal < 0 ? 1 : 0), G, shtxt
}')
EOF
    wc_=$(pick_color "$week_col")

    # (The write of quota-state lives below the SEVEN-DAY PACE: it carries that figure too.)

    # --- The SEVEN-DAY PACE, the exact twin of the five-hour one -------------------------
    # Asked for by Ema on 2026-09-05 20:43, in as many words: «voglio concettualmente la
    # stessa identica cosa anche sulla soglia dei sette giorni».
    #
    #   quota left, expressed as window time  =  (week_days * 86400) * (100 - used%) / 100
    #   pace                                  =  time to the reset  -  that
    #
    # +1g 5h : the weekly allowance dies a day and five hours BEFORE the window reopens.
    # -8h    : eight hours' worth of allowance will expire unused - room to push.
    #  0h    : the two run out together, which is the target.
    #
    # THE DENOMINATOR IS `week_days`, NOT A HARD 7. After a mid-window restart of the counter
    # the 100% in hand has fewer days to cover, and that is exactly the case where a hard 7
    # would flatter the number: it would spread the allowance over more days than it really
    # has and report room that does not exist.
    #
    # WHY THIS DOES NOT REPLACE `(oggi oltre di X%)`. Two reasons, the first being Ema's own
    # ruling of 2026-08-03: offered the swap of a pace indicator for a residual one, he
    # refused, because the question he asks himself is «finora ho lavorato troppo o troppo
    # poco», which only a figure judging the pace HELD answers. Both of these judge the pace
    # held - they are one fact in two units. The second reason is mechanical: the percentage
    # is the figure `quota-semaforo` actually enforces, so dropping it would leave the
    # enforced number invisible on the line that exists to show it. He asked for «anche».
    #
    # THE BANDS ARE SCALED, NOT REINVENTED. The five-hour reading turns amber at +15m and red
    # at +45m on an 18000s window; seven days is 33.6 times longer, which puts the twins at
    # about 8h and 25h. Rounded to 8h and 24h because a day is the unit anybody reads here.
    # The asymmetry is kept for the reason it exists there: being blocked costs more than
    # leaving allowance on the table, so the strict side is the fast one.
    week_pace_block=""; week_pace_paren=""; week_pace_bare=""
    if [ "$has_wreset" = true ] && [ -n "${week_pct:-}" ] && [ -n "${week_rem:-}" ] \
       && [ "${week_rem:-0}" -ge 0 ] 2>/dev/null; then
        # 🔴 THE DENOMINATOR IS `week_span`, THE REAL SPAN IN SECONDS -- not `week_days`.
        # `week_days` is a daily-bucket count ROUNDED UP (`G = ceil(span/86400)` above), which
        # is right for slicing a daily share and wrong for a continuous duration: after a
        # counter restart leaving a 3d12h window it reports 4, so a full allowance over a
        # 3d12h window printed `-12h` when the honest answer is `0h`. Found by an adversarial
        # review, 2026-09-05, and it is exactly the class the review existed for: the code
        # matched its own tests because the tests were written from the same wrong premise.
        #
        # 🔴 AND IT READS `week_pct`, THE RAW PERCENTAGE -- not `week_left`, which is
        # `printf "%.0f"` of it. A display-rounded input carries up to half a point of error,
        # which on a seven-day window is nearly 50 minutes: at 0.49% used `week_left` is 100,
        # and a real `+48m` printed as `0h`. Never feed a rounded figure into arithmetic whose
        # output is finer than the rounding.
        # THE SAME FIGURE IN PERCENTAGE POINTS travels out as a third field. Ema, 2026-11-20:
        # «(+x% | +7h 8m) dove +x% e il corrispettivo espresso in punti percentuale di quanto
        # si sia sopra rispetto alla media». The average is the straight line that spends the
        # 100% evenly over the span, so by now it would have used 100 * (win - left) / win;
        # the distance from it is p minus that, which simplifies to exactly 100 * x / win.
        # One fact in two units, never two measurements: the two can never disagree in sign.
        # Computed from the raw x, before the rounding to seconds. Unsigned here, with the
        # locale separator; the sign is added below from the time figure, so that a pace that
        # prints as 0h never carries a +0.0%.
        IFS=' ' read -r _wp_sec _wp_col _wp_pp <<EOF
$(LC_ALL=C awk -v p="$week_pct" -v left="$week_rem" -v win="${week_span:-604800}" -v dsep="$T_DECSEP" 'BEGIN{
    if (win < 3600) win = 604800
    rem = 100 - p; if (rem < 0) rem = 0; if (rem > 100) rem = 100
    if (left < 0) left = 0
    if (left > win) left = win          # a reset further out than the window is not one
    x = left - win * rem / 100
    pp = sprintf("%.1f", 100 * (x < 0 ? -x : x) / win); sub(/\./, dsep, pp)
    printf "%d %s %s", int(x + (x >= 0 ? 0.5 : -0.5)), (x > 86400 ? "R" : (x > 28800 ? "A" : (x >= -86400 ? "G" : "Y"))), pp
}')
EOF
        if [ -n "$_wp_sec" ]; then
            _wp_c=$(pick_color "$_wp_col")
            # TWO UNITS, LIKE THE FIVE-HOUR FIGURE — Ema, 2026-09-05: «+29h non mi piace,
            # preferisco +1g e 5h». Not taste: `(+1h 15m)` on the five-hour block already
            # carries two units, so "+1g 5h" is what the symmetry he asked for actually means.
            # `fmt_dh` gives days+hours above a day and hours+minutes below, which is the same
            # shape at both scales.
            # ROUNDED TO THE MINUTE, ONCE, from the raw seconds — the same unit the five-hour
            # figure rounds to. Rounding to the hour and then formatting would round twice: an
            # exact +59h30m became +60h and printed as three days when it is nearer two.
            _wp_abs=$(( _wp_sec < 0 ? -_wp_sec : _wp_sec ))
            _wp_abs=$(( (_wp_abs + 30) / 60 * 60 ))
            if [ "$_wp_abs" -lt 60 ]; then
                # Under a minute there is no sign to give: "-0m" on a window that has just
                # opened reads as a warning, and it is the opposite of one.
                _wp_txt="0h"
            else
                _wp_txt="$(fmt_dh "$_wp_abs")"
            fi
            [ "$_wp_abs" -ge 60 ] && { [ "$_wp_sec" -lt 0 ] && _wp_txt="-${_wp_txt}" || _wp_txt="+${_wp_txt}"; }
            # The percentage takes the sign of the time figure, and none when that reads 0h.
            if [ "$_wp_abs" -lt 60 ]; then
                _wp_pct="0%"
            else
                _wp_pct="${_wp_txt%%[!+-]*}${_wp_pp:-0}%"
            fi
            _wp_txt="${_wp_pct} | ${_wp_txt}"
            # IT IS ITS OWN BLOCK: see the width note above. It carries the "7d" prefix because
            # a bare "+29h" after a separator could be taken for the five-hour figure, which is
            # the one thing it must never be.
            # Two shapes of the same figure. Which one is used is decided further down,
            # where the terminal width is known: `week_pace_paren` in brackets on the end of
            # the seven-day block when it fits, `week_pace_block` as a block of its own when
            # it does not. The standalone form carries the "7d" prefix because a bare "+29h"
            # after a separator could be taken for the five-hour figure, which is the one
            # thing it must never be; inside the seven-day block that prefix would be noise.
            week_pace_bare="$_wp_txt"
            week_pace_paren="${_wp_c}(${_wp_txt})${GRAY}"
            week_pace_block="${GRAY}7d ${T_PACE} ${_wp_c}${_wp_txt}${GRAY}"
        fi
    fi

    # Exposes the 7-day numbers to whoever does NOT receive the status line JSON
    # (unattended sessions, which have to respect its spending ceiling).
    # Atomic write: a reader must never be able to see a half-written file.
    # ONLY if our snapshot won the freshness comparison above. Without this condition every
    # open session rewrote its own numbers here on every redraw, including one that had been
    # idle for hours, and since `ts` is reset to "now" the stale data presented itself as
    # fresh. Measured 2026-09-03 at 19:10: the spend guard read 66% (the value from before
    # the 15:41 reset) while the live number was 2%, and it blocked good work. It is the same
    # disease already cured for `rate-limits.json` on 2026-08-20: the cure had never been
    # extended to the file the guard actually reads. Here it errs in BOTH directions, so
    # "err on the strict side" is not enough: when nobody is fresh the file simply stays
    # behind and carries its `ts`, which the reader already checks (MAX_AGE) - an admittedly
    # old file beats one that lies.
    # THE FIGURES THE LINE PRINTS, FOR A READER THAT DRAWS THEM ELSEWHERE (asked for by Ema on
    # 2026-12-07: «quelli che mi comunica pacekeeper sono quelli che vorrei leggere anche sullo
    # Stream Deck»). Appended after the six original keys, so every existing reader, which
    # picks keys by name, reads exactly what it read before. They are the figures as PRINTED,
    # rounded the way the line rounds them, never a second computation for someone else to
    # redo: a reader that recomputed them would drift from the line the day either changes.
    #   five_pace_s     the five-hour pace in seconds, signed, rounded to the minute (the "(+4m)")
    #   five_pace_band  its colour band: G within, A/R too fast, Y too slow
    #   week_pace_s     the seven-day pace in seconds, signed, rounded to the minute; 0 when it prints 0h
    #   week_pace_pp    the same in percentage points as printed, signed, dot decimal; 0 when 0h
    #   week_pace_band  its colour band, as above
    #   day_share       the share of one full day, the "of 21.0%" in the bracket
    #   week_span_s     the real span of the window in seconds (fewer than 7 days after a restart)
    #   week_end_ts     where the window really ends: the reset, or an announced restart before it
    # Empty when the line has no such figure (no five-hour data, a window with no pace).
    _ex_f5=""; _ex_b5=""
    if [ -n "${five_pace:-}" ]; then _ex_f5="${_fp_sec:-}"; _ex_b5="${_fp_col:-}"; fi
    _ex_w7=""; _ex_p7=""; _ex_b7=""
    if [ -n "${week_pace_bare:-}" ]; then
        if [ "$_wp_abs" -lt 60 ]; then _ex_w7=0; _ex_p7=0
        elif [ "$_wp_sec" -lt 0 ]; then _ex_w7="-$_wp_abs"; _ex_p7="-${_wp_pp//,/.}"
        else _ex_w7="$_wp_abs"; _ex_p7="${_wp_pp//,/.}"; fi
        _ex_b7="$_wp_col"
    fi
    if [ "$has_wreset" = true ] && [ "$PK_PUBLISH" != no ] \
       && [ "${_rl_write:-no}" = yes ] && [ "${_rl_fresh:-no}" = yes ] \
       && [ "${_rl_took_lock:-no}" = yes ]; then
        { { printf 'day_idx=%s\nbalance=%s\nover=%s\nweek_used_pct=%s\nweek_days=%s\nts=%s\n' \
            "$day_idx" "${balance//,/.}" "$over" "$week_pct_meas" "${week_days:-7}" "$now"
          printf 'five_pace_s=%s\nfive_pace_band=%s\nweek_pace_s=%s\nweek_pace_pp=%s\nweek_pace_band=%s\nday_share=%s\nweek_span_s=%s\nweek_end_ts=%s\n' \
            "$_ex_f5" "$_ex_b5" "$_ex_w7" "$_ex_p7" "$_ex_b7" "${week_share//,/.}" "$week_span" "$(( now + week_rem ))"
          # The estimated figure the line computed with (see "THE FRACTION OF A POINT"), only
          # when there is one: `week_used_pct` stays the measured whole point it always was.
          if [ -n "$week_est" ]; then printf 'week_used_est=%s\n' "$week_est"; fi
          } > "$HOME/.claude/quota-state.tmp.$$" \
            && mv -f "$HOME/.claude/quota-state.tmp.$$" "$HOME/.claude/quota-state"; } 2>/dev/null
    fi

    # --- THE WEEKLY BAR, ON A PLAN WITH NO FIVE-HOUR WINDOW ---
    # Ema, 2026-12-14: on Max 5x the five-hour block was the thing read at a glance; on Ultra
    # there is only the week, and he wants to SEE it - a bar, and a vertical mark where a
    # constant pace would be now (the Deckard agents page draws the same thing with a triangle;
    # he chose the full bar, like the context bar on line one, with a mark instead).
    # Twenty cells of 5%, filled in eighths; the mark replaces the cell that holds the straight
    # line's position (the share of the real window elapsed, the same yardstick as the pace
    # bracket). The fill takes the colour of the pace bracket beside it, band for band: a bar
    # orange next to a green `(+1.6% | +2h 1m)` said two things about one fact (seen live on
    # 2026-12-14, the first hour of 1.4.23). Only without a five-hour block: on Max nothing changes.
    week_bar=""
    if [ -z "$five_pct" ] && [ -z "$five_reset" ] && [ "$has_wreset" = true ] && [ -n "${week_pct:-}" ]; then
        week_bar=$(LC_ALL=C awk -v p="$week_pct" -v left="$week_rem" -v win="${week_span:-604800}" \
            -v cf="${_wp_c:-$GIT_GREEN}" -v cm=$'\033[1;97m' -v ce="$GRAY" 'BEGIN{
            n = 20; if (win < 3600) win = 604800; if (left > win) left = win; if (left < 0) left = 0
            should = 100 * (win - left) / win
            m = int(should / 5); if (m > n - 1) m = n - 1; if (m < 0) m = 0
            e = int(p / 100 * n * 8 + 0.5); if (e < 0) e = 0; if (e > n * 8) e = n * 8
            split("▏ ▎ ▍ ▌ ▋ ▊ ▉", part, " ")
            s = ""; cur = ""
            for (i = 0; i < n; i++) {
                if (i == m) { k = cm; g = "│" }
                else {
                    c = e - i * 8
                    if (c >= 8) { k = cf; g = "█" } else if (c > 0) { k = cf; g = part[c] } else { k = ce; g = "░" }
                }
                if (k != cur) { s = s k; cur = k }
                s = s g
            }
            printf "%s", s
        }')
    fi

    week_block="${GRAY}7d"
    [ -n "$week_bar" ] && week_block="${week_block} ${week_bar}${GRAY}"
    if [ "$has_wreset" = true ]; then
        # The "/G" says how many days the 100% in hand really has to last: 7 normally, fewer
        # after a mid-window restart of the counter.
        # When the window is short, the anomaly is in the DENOMINATOR: it is the 2 where you
        # expect a 7. So that is what gets coloured. There used to be a symbol here that
        # explained WHY; it was removed on 2026-09-03 because nobody can decode it - and the
        # proof is that the person who asked for it read it as an absurdity. Colouring the
        # slash alone is not enough either: a coloured separator on an already colourful line
        # reads as decoration.
        # And the colour is the EMPHASIS, never the information: someone who cannot tell the
        # colours apart, or who pipes the line into a file, still reads "/2" and knows
        # everything they need to know.
        # shellcheck disable=SC2059  # T_DAY_IDX is a format on purpose: prefix or suffix per language
        _didx=$(printf "$T_DAY_IDX" "$day_idx")
        if [ "${week_days:-7}" -lt 7 ] 2>/dev/null; then
            week_block="${week_block} ${CYAN}${_didx}${ORANGE}/${week_days}${GRAY}"
        else
            week_block="${week_block} ${CYAN}${_didx}/7${GRAY}"
        fi
    fi
    week_block="${week_block} ${wc_}${T_LEFT} ${week_est:+~}${week_left}%${GRAY}"
    if [ "$has_wreset" = true ]; then
        # "resets", not "renews": on this line it lives next to the BILLING countdown, and
        # two similar words for two different clocks is exactly how one gets mistaken for the
        # other. This is about usage limits, never about money.
        week_block="${week_block} · ${T_RESETS} $(fmt_dh $week_rem)"
        # The percentage and the time live INSIDE ONE pair of brackets, separated by a
        # middle dot: they are one fact in two units, and two adjacent bracket groups would
        # read as two independent measurements. The colour of each half is its own, because
        # they can honestly disagree - the percentage judges today against today's share,
        # the time judges the whole remaining window.
        # "7.8% of 23.2%": the second figure is the share of one full day, the yardstick the
        # first one is measured against. It is printed ALWAYS, not only when the window is
        # short: a reader who sees `of 14.3%` every week is the one who notices `of 23.2%`
        # the day the counter restarts. Asked for on 2026-09-17, when a 5-day window read
        # exactly like a 7-day one and the daily share had to be worked out by hand.
        # The block without the yardstick is kept aside: the share costs nine columns, and on
        # a terminal too narrow for the full block the assembly below falls back to this one
        # rather than let the bracket be cut off at the right edge.
        if [ "$over" = "1" ]; then
            week_block_noshare="${week_block} ${RED}(${T_OVER} ${balance}%)${GRAY}"
            week_block="${week_block} ${RED}(${T_OVER} ${balance}% ${T_OF} ${week_share}%)${GRAY}"
        else
            week_block_noshare="${week_block} ${GIT_GREEN}(${T_STILL} ${balance}%)${GRAY}"
            week_block="${week_block} ${GIT_GREEN}(${T_STILL} ${balance}% ${T_OF} ${week_share}%)${GRAY}"
        fi
    fi
    # The estimate lives in the week block only: everything after it (the readings log above
    # all) records what the server said.
    week_pct=$week_pct_meas
fi

# --- The bmad-loop run block ---
# It appears ONLY when there is something to look at: a live run, or one that recently died
# badly. Finished and stopped runs stay in the listing forever, so showing them would occupy
# the line forever.
# The real work is done by ~/.claude/statusline-bmad.py, which documents bmad-loop's TWO state
# vocabularies: list and status do NOT use the same words for the same run.
# Cost: a 60s cache when there is nothing, 30s when a run is alive.
bmad_block=""
if ! pk_off bmad && command -v bmad-loop >/dev/null 2>&1 && [ -f "$HOME/.claude/statusline-bmad.py" ]; then
    _bm_key=$(printf '%s' "$cwd" | cksum | cut -d' ' -f1)
    _bm_cache="${cache_dir}/bmad-${_bm_key}"
    _bm_payload=""
    _bm_fresh=""
    if [ -f "$_bm_cache" ]; then
        IFS= read -r _bm_until < "$_bm_cache" 2>/dev/null
        if [ -n "$_bm_until" ] && [ "$now" -lt "$_bm_until" ] 2>/dev/null; then
            _bm_payload=$(tail -n +2 "$_bm_cache" 2>/dev/null)
            _bm_fresh=yes
        fi
    fi
    if [ -z "$_bm_fresh" ]; then
        _bm_payload=$(PK_UI_LANG="$UI_LANG" python3 "$HOME/.claude/statusline-bmad.py" "$cwd" 2>/dev/null)
        # FAIL (or nothing at all) = the probe could not read, NOT "no run": a run that is
        # alive must not vanish for a cached minute because bmad-loop was slow once
        # (measured 2026-09-13 under load 8). Keep the last good reading, if any.
        case "$_bm_payload" in FAIL|"")
            _bm_payload=$( [ -f "$_bm_cache" ] && tail -n +2 "$_bm_cache" 2>/dev/null )
            [ -z "$_bm_payload" ] && _bm_payload="NONE" ;;
        esac
        if [ "$_bm_payload" = "NONE" ]; then _bm_ttl=60; else _bm_ttl=30; fi
        mkdir -p "$cache_dir" 2>/dev/null
        _bm_tmp="${_bm_cache}.$$"
        { printf '%s
' "$(( now + _bm_ttl ))"; printf '%s
' "$_bm_payload"; } > "$_bm_tmp" 2>/dev/null &&
            mv -f "$_bm_tmp" "$_bm_cache" 2>/dev/null
    fi

    if [ -n "$_bm_payload" ] && [ "$_bm_payload" != "NONE" ]; then
        IFS=$'' read -r _bm_status _bm_story _bm_phase _bm_elapsed _bm_reason _bm_grace _bm_defer <<< "$_bm_payload"
        case "$_bm_status" in
            running|in-progress)
                # No duration rather than a made-up one. `${_bm_elapsed:-0}` turned an
                # age the helper could not establish into "0m", which is a plausible
                # number and therefore reads as a measurement - and a run stuck at "0m"
                # looks like a stalled run rather than a broken clock.
                _bm_body="${GIT_GREEN}⏵${GRAY}"
                [ -n "$_bm_elapsed" ] && _bm_body="${_bm_body} $(fmt_hm "$_bm_elapsed")"
                [ -n "$_bm_phase" ] && _bm_body="${_bm_body} (${_bm_phase})"
                [ "$_bm_grace" = "1" ] && _bm_body="${_bm_body} · ${T_GRACEFUL}"
                ;;
            paused)
                _bm_body="${ORANGE}⏸ ${T_PAUSED}${GRAY}"
                [ -n "$_bm_reason" ] && _bm_body="${_bm_body}: ${_bm_reason}"
                [ -n "$_bm_phase" ] && _bm_body="${_bm_body} (${_bm_phase})"
                ;;
            manual)
                # A PAUSED run somebody has declared theirs (card `.bmad-loop/supervisor/<id>/
                # manual.json`, read by statusline-bmad.py): the reason is the hand-over step,
                # not the escalation text. Ema 2026-09-22: «non è vero che è in pausa ferma».
                _bm_body="${BLUE}⚒ ${T_MANUAL}${GRAY}"
                [ -n "$_bm_reason" ] && _bm_body="${_bm_body}: ${_bm_reason}"
                [ -n "$_bm_elapsed" ] && _bm_body="${_bm_body} · $(fmt_hm "$_bm_elapsed")"
                ;;
            crashed)     _bm_body="${RED}✖ ${T_CRASH}${GRAY}" ;;
            interrupted) _bm_body="${RED}✖ ${T_INTERRUPTED}${GRAY}" ;;
            *)           _bm_body="${ORANGE}✖ ${T_UNKNOWN}${GRAY}" ;;
        esac
        [ "${_bm_defer:-0}" -gt 0 ] 2>/dev/null && _bm_body="${_bm_body} · ${_bm_defer} ${T_DEFERRED}"
        bmad_block="${GRAY}bmad ${CYAN}${_bm_story}${GRAY} ${_bm_body}"
    fi
fi

# --- Updates available for bmad-loop and BMAD Method ---
# WHAT IT SHOWS, and only that: the tools that HAVE something newer, with the new version
# in brackets. Nothing when everything is current — asked for in exactly those terms.
#
# THE SPLIT THAT MAKES IT FREE. Asking the network takes a second or two and this line
# redraws every few; so the two halves are separated by how much they cost:
#
#   what is PUBLISHED   network. Fetched by `bmad-versions.sh`, DETACHED, at most once
#                       every 30 minutes and only when the cache has gone stale. The
#                       status line never waits for it and never fails with it.
#   what is INSTALLED   local and free, so it is read HERE, at draw time. That is not a
#                       detail: it means the notice disappears the instant an upgrade
#                       lands, instead of lingering until the next fetch.
#
# THE TWO TOOLS ARE NOT VERSIONED THE SAME WAY, and treating them alike gets both wrong:
#
#   bmad-loop     ONE version for the machine. Installed through `uv`, so the version is
#                 legible from a directory NAME under uv's tool tree - no process, no
#                 network. `bmad-loop --version` would cost a python start-up on every
#                 redraw, which is why the fallback for non-uv installs comes from the
#                 fetched file instead and is allowed to be a few hours old.
#   BMAD Method   ONE VERSION PER PROJECT, in `_bmad/_config/manifest.yaml`. So this is
#                 read relative to the directory the session is in, walking up to the
#                 project root - the answer is genuinely different in two terminals.
#
# 🔴 AND IT HAS TWO CHANNELS, `latest` and `next`, which is not pedantry: some projects
# deliberately track prereleases (measured 2026-09-05: two of them on 6.10.1-next.12). A
# project on `next` compared against `latest` is told to move to a version that is not on
# its channel, every single redraw, for ever. The channel is chosen by what is INSTALLED.
bmad_upd=""; _bu_mid=""; _bu_short=""
_bv_loop_have=""
_bv_man=""
if ! pk_off bmad; then
    # WHO THIS BLOCK IS FOR, established BEFORE anything is read or fetched. The run block
    # above is gated on `command -v bmad-loop`; this one cannot be, because BMAD Method is
    # a per-project install that does not imply the loop. But the mirror of that is that
    # neither may it run for somebody who has NEITHER: on a machine with no bmad at all it
    # would walk directories on every redraw and, worse, reach the NETWORK every half hour
    # for a tool that is not installed. So relevance is decided first, from two local and
    # free facts, and everything else hangs off it.
    # A directory NAME is input too: it is printed, and a directory can be called anything.
    # The last match wins, and with a well-formed uv tree there is exactly one.
    for _d in "$HOME"/.local/share/uv/tools/bmad-loop/lib/python*/site-packages/bmad_loop-*.dist-info; do
        [ -d "$_d" ] || continue
        _bv_c=${_d##*/bmad_loop-}; _bv_c=${_bv_c%.dist-info}
        case "$_bv_c" in ''|*[!0-9A-Za-z._-]*) continue ;; esac
        _bv_loop_have=$_bv_c
    done
    # Bounded, because an unbounded walk from a directory that is not in a project climbs
    # to / on every single redraw and does it silently. Three corrections over the first
    # version, all of them found by review rather than by use:
    #   - EIGHT WAS TOO FEW and failed in the direction of silence: a project root nine
    #     levels above the session's directory was simply never seen, and the user got no
    #     notice with no hint why. The walk stops at the FIRST hit, so a larger bound costs
    #     nothing whenever there is something to find, and only bounds the hopeless case.
    #   - A RELATIVE PATH SPUN IN PLACE: `${d%/*}` on `src` yields `src` again, so the loop
    #     tested the same directory to exhaustion. It now stops the moment a hop stops
    #     shortening the path, which covers a bare name and `/` alike.
    #   - Only an ABSOLUTE path is walked at all. Claude Code hands us one; anything else
    #     is not a path we can resolve without guessing the working directory.
    case "$cwd" in /*) _bv_dir=$cwd ;; *) _bv_dir="" ;; esac
    _bv_hops=0
    while [ -n "$_bv_dir" ] && [ "$_bv_hops" -lt 24 ]; do
        if [ -r "$_bv_dir/_bmad/_config/manifest.yaml" ]; then _bv_man="$_bv_dir/_bmad/_config/manifest.yaml"; break; fi
        _bv_up=${_bv_dir%/*}
        [ "$_bv_up" = "$_bv_dir" ] && break        # no slash left: nothing above this
        _bv_dir=$_bv_up; _bv_hops=$(( _bv_hops + 1 ))
    done
fi
if [ -n "$_bv_loop_have" ] || [ -n "$_bv_man" ] || command -v bmad-loop >/dev/null 2>&1; then
    _bv_file="$HOME/.claude/bmad-versions"
    _bv_stamp=0; _bv_loop_latest=""; _bv_loop_inst=""; _bv_m_latest=""; _bv_m_next=""
    _bv_loop_rel=""; _bv_m_rel=""
    if [ -r "$_bv_file" ]; then
        # 🔴 EVERY VALUE IS FILTERED BEFORE IT IS BELIEVED, because every one of them is
        # PRINTED ONTO THE TERMINAL. A version string is digits, letters, dot, dash and
        # underscore; anything else is dropped whole. Without this, a crafted entry such as
        # `loop_latest=2.0.0<ESC>]52;c;…<BEL>` compares as newer and emits an OSC 52
        # clipboard sequence on every single redraw. It never reaches a shell — but a
        # terminal escape is not a lesser thing than a shell escape when it is repeated
        # eight times a minute. The file is ours to write and anybody's to tamper with.
        _bv_clean() { case "$1" in ''|*[!0-9A-Za-z._-]*) printf '' ;; *) printf '%s' "$1" ;; esac; }
        # The release lists are the same characters plus the comma between them.
        _bv_clean_list() { case "$1" in ''|*[!0-9A-Za-z._,-]*) printf '' ;; *) printf '%s' "$1" ;; esac; }
        while IFS='=' read -r _k _v; do
            case "$_k" in
                stamp)          _bv_stamp=$(_bv_clean "$_v") ;;
                loop_latest)    _bv_loop_latest=$(_bv_clean "$_v") ;;
                loop_installed) _bv_loop_inst=$(_bv_clean "$_v") ;;
                method_latest)  _bv_m_latest=$(_bv_clean "$_v") ;;
                method_next)    _bv_m_next=$(_bv_clean "$_v") ;;
                loop_releases)   _bv_loop_rel=$(_bv_clean_list "$_v") ;;
                method_releases) _bv_m_rel=$(_bv_clean_list "$_v") ;;
            esac
        done < "$_bv_file"
    fi
    case "$_bv_stamp" in ''|*[!0-9]*) _bv_stamp=0 ;; esac

    # Refresh, detached, when the file is older than six hours. Rate-limited by a stamp
    # file rather than a lock: two redraws racing inside the same second would both spawn,
    # and the fetcher's write is atomic, so the race is harmless - while a stale LOCK left
    # behind by a killed fetcher would switch the whole thing off silently, which is not.
    if [ "$PK_CAN_WRITE" = yes ] && [ -x "$HOME/.claude/bmad-versions.sh" ] \
       && [ $(( now - _bv_stamp )) -gt 21600 ]; then
        _bv_try="${cache_dir}/bmad-versions.attempt"
        _bv_last=0
        [ -r "$_bv_try" ] && IFS= read -r _bv_last < "$_bv_try" 2>/dev/null
        case "$_bv_last" in ''|*[!0-9]*) _bv_last=0 ;; esac
        if [ $(( now - _bv_last )) -gt 1800 ]; then
            mkdir -p "$cache_dir" 2>/dev/null
            printf '%s\n' "$now" > "$_bv_try" 2>/dev/null
            ( "$HOME/.claude/bmad-versions.sh" >/dev/null 2>&1 & ) >/dev/null 2>&1
        fi
    fi

    # Is `b` newer than `a`?
    #
    # 🔴 THE RELEASE AND THE PRERELEASE ARE SPLIT APART, and the first version of this did
    # not do it. It compared digits in order, so `6.0.0-Beta.8` became 6·0·0·8 and
    # `6.0.0` became 6·0·0 - and it answered that the STABLE RELEASE IS NOT NEWER than
    # the beta that preceded it. Those are not invented versions: bmad-method published
    # `6.0.0-Beta.0` through `6.0.0-Beta.8` and then `6.0.0`, all of them on npm today. A
    # project sitting on the beta would have been told, for ever, that it was up to date.
    #
    # So: compare the release parts numerically; on a tie, a version WITH a prerelease is
    # LOWER than the same version without one, which is the semver rule and also plain
    # sense - a beta comes before what it is a beta of. Two prereleases of the same release
    # compare on their own numbers, then lexically.
    pk_newer() {
        [ -n "$1" ] && [ -n "$2" ] || return 1
        awk -v a="$1" -v b="$2" 'BEGIN{
            sub(/^[vV]/, "", a); sub(/^[vV]/, "", b)   # a tag may carry a leading v
            ai = index(a, "-"); ar = ai ? substr(a, 1, ai-1) : a; ap = ai ? substr(a, ai+1) : ""
            bi = index(b, "-"); br = bi ? substr(b, 1, bi-1) : b; bp = bi ? substr(b, bi+1) : ""
            n = split(ar, x, /[^0-9]+/); m = split(br, y, /[^0-9]+/)
            k = (n > m) ? n : m
            for (i = 1; i <= k; i++) {
                p = (i <= n && x[i] != "") ? x[i] + 0 : 0
                q = (i <= m && y[i] != "") ? y[i] + 0 : 0
                if (q > p) exit 0
                if (q < p) exit 1
            }
            if (ap != "" && bp == "") exit 0      # 6.0.0-Beta.8 -> 6.0.0 : newer
            if (ap == "" && bp != "") exit 1      # 6.0.0 -> 6.0.0-Beta.8 : older
            if (ap == "" && bp == "") exit 1      # the same version
            n = split(ap, x, /[^0-9]+/); m = split(bp, y, /[^0-9]+/)
            k = (n > m) ? n : m
            for (i = 1; i <= k; i++) {
                p = (i <= n && x[i] != "") ? x[i] + 0 : 0
                q = (i <= m && y[i] != "") ? y[i] + 0 : 0
                if (q > p) exit 0
                if (q < p) exit 1
            }
            exit (bp > ap) ? 0 : 1
        }'
    }

    # How many FINAL releases lie after `have`, up to and including `want`: the "3 behind"
    # printed next to an update. One awk for the whole list, with the same ordering rules
    # as pk_newer above (release parts numerically, a prerelease below its own release).
    # The list holds final releases only, so a project on 6.12.1-next.2 counts 6.12.1 as
    # one it is missing - which it is. Prints nothing when the list is empty or the count
    # is zero, so an old cache file without lists simply shows no count.
    pk_behind() {
        [ -n "$1" ] && [ -n "$2" ] && [ -n "$3" ] || return 0
        awk -v a="$1" -v b="$2" -v l="$3" '
        function cmp(x, y,   xi, xr, xp, yi, yr, yp, n, m, k, i, p, q, xs, ys) {
            sub(/^[vV]/, "", x); sub(/^[vV]/, "", y)
            xi = index(x, "-"); xr = xi ? substr(x, 1, xi-1) : x; xp = xi ? substr(x, xi+1) : ""
            yi = index(y, "-"); yr = yi ? substr(y, 1, yi-1) : y; yp = yi ? substr(y, yi+1) : ""
            n = split(xr, xs, /[^0-9]+/); m = split(yr, ys, /[^0-9]+/)
            k = (n > m) ? n : m
            for (i = 1; i <= k; i++) {
                p = (i <= n && xs[i] != "") ? xs[i] + 0 : 0
                q = (i <= m && ys[i] != "") ? ys[i] + 0 : 0
                if (p < q) return -1
                if (p > q) return 1
            }
            if (xp != "" && yp == "") return -1
            if (xp == "" && yp != "") return 1
            if (xp == "" && yp == "") return 0
            n = split(xp, xs, /[^0-9]+/); m = split(yp, ys, /[^0-9]+/)
            k = (n > m) ? n : m
            for (i = 1; i <= k; i++) {
                p = (i <= n && xs[i] != "") ? xs[i] + 0 : 0
                q = (i <= m && ys[i] != "") ? ys[i] + 0 : 0
                if (p < q) return -1
                if (p > q) return 1
            }
            return (xp < yp) ? -1 : ((xp > yp) ? 1 : 0)
        }
        BEGIN {
            n = split(l, v, ","); c = 0
            for (i = 1; i <= n; i++) {
                # Only a final release counts, whatever the cache file holds: it is ours to
                # write and anybody to tamper with, and a stray "7junk" or "7.1.0-next.1"
                # would otherwise be counted as a release you are missing.
                if (v[i] !~ /^[vV]?[0-9]+(\.[0-9]+)*$/ || seen[v[i]]++) continue
                if (cmp(v[i], a) > 0 && cmp(v[i], b) <= 0) c++
            }
            if (c > 0) print c
        }'
    }
    # "6.12.4 → 7.2.0 (3 behind)", or without the count when it is not known.
    # 🔴 THE INSTALLED VERSION IS FILTERED HERE, because it was never printed before: it
    # comes from the project's own manifest, a file that arrives with any cloned repository,
    # and an escape sequence hidden in it would reach the terminal on every redraw. Anything
    # but a version's characters and the notice falls back to naming the target alone.
    # $5 is how much of it fits: `full` with the count, `mid` without it, `short` the old
    # `name (target)`. The line is assembled from the widest form that fits the terminal,
    # because past the right edge Claude Code cuts, it does not wrap.
    pk_upd_text() {  # $1 name, $2 installed, $3 target, $4 release list, $5 full|mid|short
        local n
        case "$2" in
            ''|*[!0-9A-Za-z._-]*) printf '%s (%s)' "$1" "$3"; return 0 ;;
        esac
        [ "${5:-full}" = short ] && { printf '%s (%s)' "$1" "$3"; return 0; }
        printf '%s %s → %s' "$1" "$2" "$3"
        [ "${5:-full}" = mid ] && return 0
        n=$(pk_behind "$2" "$3" "$4")
        # shellcheck disable=SC2059
        [ -n "$n" ] && printf " ($T_BEHIND)" "$n"
    }

    # --- bmad-loop: installed version already read above, no process ---
    [ -z "$_bv_loop_have" ] && _bv_loop_have=$_bv_loop_inst
    if pk_newer "$_bv_loop_have" "$_bv_loop_latest"; then
        bmad_upd=$(pk_upd_text bmad-loop "$_bv_loop_have" "$_bv_loop_latest" "$_bv_loop_rel" full)
        _bu_mid=$(pk_upd_text bmad-loop "$_bv_loop_have" "$_bv_loop_latest" "" mid)
        _bu_short=$(pk_upd_text bmad-loop "$_bv_loop_have" "$_bv_loop_latest" "" short)
    fi

    # --- BMAD Method: per project, from the manifest located above ---
    if [ -n "$_bv_man" ]; then
        # The FIRST `version:` under `installation:`, not any of the per-module ones that
        # follow it: those are the same number today and are free to diverge tomorrow.
        _bv_m_have=$(awk '/^installation:/{f=1; next} f && /^[[:space:]]+version:/{gsub(/[[:space:]"]/,"",$2); print $2; exit} f && /^[^[:space:]]/{exit}' "$_bv_man" 2>/dev/null)
        # 🔴 "A HYPHEN MEANS THE `next` CHANNEL" IS FALSE, and the first version of this
        # believed it. bmad-method has published prereleases under `latest` - the whole
        # `6.0.0-Beta.*` series - so a project on `6.0.0-Beta.8` was classified as `next`
        # purely because of the hyphen, and then offered nothing at all when `next` was
        # empty, while the stable `6.0.0` sat there unmentioned.
        #
        # What holds instead, without guessing a channel: a STABLE install is only ever
        # offered `latest`, because nagging somebody onto a prerelease is the one direction
        # that is never safe. A PRERELEASE install is offered whichever of the two channels
        # is genuinely newer than what it has, and the greater one when both are.
        _bv_m_want=""
        case "$_bv_m_have" in
            *-*)
                pk_newer "$_bv_m_have" "$_bv_m_latest" && _bv_m_want=$_bv_m_latest
                if pk_newer "$_bv_m_have" "$_bv_m_next"; then
                    if [ -z "$_bv_m_want" ] || pk_newer "$_bv_m_want" "$_bv_m_next"; then
                        _bv_m_want=$_bv_m_next
                    fi
                fi
                ;;
            *)  pk_newer "$_bv_m_have" "$_bv_m_latest" && _bv_m_want=$_bv_m_latest ;;
        esac
        if [ -n "$_bv_m_want" ]; then
            [ -n "$bmad_upd" ] && { bmad_upd="${bmad_upd} · "; _bu_mid="${_bu_mid} · "; _bu_short="${_bu_short} · "; }
            bmad_upd="${bmad_upd}$(pk_upd_text bmad-method "$_bv_m_have" "$_bv_m_want" "$_bv_m_rel" full)"
            _bu_mid="${_bu_mid}$(pk_upd_text bmad-method "$_bv_m_have" "$_bv_m_want" "" mid)"
            _bu_short="${_bu_short}$(pk_upd_text bmad-method "$_bv_m_have" "$_bv_m_want" "" short)"
        fi
    fi
    if [ -n "$bmad_upd" ]; then
        bmad_upd="${ORANGE}⬆${GRAY} ${bmad_upd}"
        _bu_mid="${ORANGE}⬆${GRAY} ${_bu_mid}"
        _bu_short="${ORANGE}⬆${GRAY} ${_bu_short}"
    fi
fi

# The subscription renewal block.
# The date is NOT exposed by Claude Code: it goes by hand into ~/.claude/subscription.conf
#   RENEWAL_DAY=14           -> monthly renewal, the 14th of each month
#   RENEWAL=2027-03-14       -> a fixed date (add PERIOD=yearly if it recurs annually)
renew_block=""
renew_conf="$HOME/.claude/subscription.conf"
renew_days=""
renew_hhmm=""
renew_cache="${cache_dir}/renew"

# The number of days changes once a day: caching it until midnight avoids starting python3
# on every refresh of the status line.
if [ -f "$renew_cache" ] && [ ! "$renew_conf" -nt "$renew_cache" ]; then
    IFS=' ' read -r cached_until cached_days cached_time < "$renew_cache" 2>/dev/null
    if [ -n "$cached_until" ] && [ "$now" -lt "$cached_until" ] 2>/dev/null; then
        renew_days="$cached_days"
        renew_hhmm="$cached_time"
    fi
fi

if [ -z "$renew_days" ] && [ -f "$renew_conf" ]; then
    # Two values in one go: the days to the charge, and how long that number stays valid.
    # The second is NOT always midnight: on renewal day the number changes at the INSTANT of
    # the charge, not at midnight. Measured 2026-09-03: charged at 15:41, and at 17:10 the
    # line still read "billed today, expected at 15:41" - future tense for something that had
    # already happened, on the one day of the year anybody looks at it.
    # The program goes in through a QUOTED heredoc, never `python3 -c "..."`. Inside a
    # double-quoted shell string every `"` in the Python - including the ones in its own
    # comments - closes the string, and whatever follows is word-split. Measured 2026-09-03:
    # a comment reading `"today" becomes "in 30 days"` cut the program at the spaces inside
    # `in 30 days`; python received a block that ended on `if target:` with nothing under it,
    # raised an IndentationError into a discarded stderr, and printed nothing. The countdown
    # to the charge disappeared from the status line with no error anywhere on the machine,
    # and only when the config file was next touched - the cached number was serving until
    # then. A quoted heredoc expands nothing, so no comment can ever do this again.
    renew_raw=$(python3 - "$renew_conf" 2>/dev/null <<'PY'
import calendar, datetime, sys

conf = {}
try:
    with open(sys.argv[1]) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith('#') or '=' not in line:
                continue
            k, v = line.split('=', 1)
            conf[k.strip().upper()] = v.strip()
except Exception:
    sys.exit()

now_dt = datetime.datetime.now()
today = now_dt.date()

# The time of the charge, when declared. It does two things: stops an already-completed
# charge from counting as "today", and expires the cache at the right instant.
hhmm = None
try:
    _h, _m = conf.get('RENEWAL_TIME', '').split(':')
    hhmm = datetime.time(int(_h), int(_m))
except Exception:
    hhmm = None

def instant(d):
    # With no declared time the charge counts for the whole day: midnight of the day AFTER,
    # so "today" stays "today" until the day ends, exactly as it behaved before.
    if hhmm is None:
        return datetime.datetime.combine(d + datetime.timedelta(days=1), datetime.time(0, 0))
    return datetime.datetime.combine(d, hhmm)

target = None

if conf.get('RENEWAL_DAY'):
    try:
        day = int(conf['RENEWAL_DAY'])
        y, m = today.year, today.month
        for _ in range(4):
            cand = datetime.date(y, m, min(day, calendar.monthrange(y, m)[1]))
            if instant(cand) > now_dt:
                target = cand
                break
            m += 1
            if m > 12:
                m, y = 1, y + 1
    except Exception:
        pass
elif conf.get('RENEWAL'):
    try:
        target = datetime.date.fromisoformat(conf['RENEWAL'])
        if instant(target) <= now_dt and conf.get('PERIOD', '').lower() == 'yearly':
            for yy in (today.year, today.year + 1):
                cand = target.replace(year=yy)
                if instant(cand) > now_dt:
                    target = cand
                    break
        if instant(target) <= now_dt:
            target = None
    except Exception:
        pass

if target:
    # The number is good until the next midnight, BUT on the day of the charge it expires at
    # the instant of the charge: that is where "today" becomes "in 30 days".
    midnight = datetime.datetime.combine(today + datetime.timedelta(days=1), datetime.time(0, 0))
    until = min(midnight, instant(target)) if target == today else midnight
    # The time goes back out as a THIRD field. Whoever draws the countdown must not parse
    # this file a second time: two parsers mean two grammars, and the shell one accepted
    # 99:99 - ninety-nine hours after midnight - while this one had already rejected it.
    print((target - today).days, int(until.timestamp()), hhmm.strftime('%H:%M') if hhmm else '-')
PY
)
    IFS=' ' read -r renew_days renew_until renew_hhmm <<EOF
$renew_raw
EOF

    if [ -n "$renew_days" ] && [ -n "$renew_until" ]; then
        mkdir -p "$cache_dir" 2>/dev/null
        tmp_renew="${renew_cache}.$$"
        printf '%s %s %s' "$renew_until" "$renew_days" "${renew_hhmm:--}" > "$tmp_renew" 2>/dev/null &&
            mv -f "$tmp_renew" "$renew_cache" 2>/dev/null
    fi
fi

# --- The active PLAN, which belongs next to the billing countdown ---
# "what I pay" and "how much I can work" are two different things, and the second depends on
# the TIER: the same percentage on Max 5x is worth a quarter of what it is on Max 20x. The
# real tier is written by Claude Code into ~/.claude.json when it refreshes the account
# profile; a TIER= line in subscription.conf overrides it, for when you already know what is
# about to change.
# Six-hour cache: the plan does not change between one refresh of the status line and the next.
tier_label=""
# The cache name carries the generation of the reader: a cache written by a version that did not
# know `planDisplayName` holds "Max 20x" for an Ultra account, and must not be believed for six
# more hours by the version that does.
tier_cache="${cache_dir}/tier-v2"
# The six-hour cache has to be broken when the SOURCE changes too, not only by the manual
# override. Measured 2026-09-03: the plan changed to Max 5x at 15:41, ~/.claude.json already
# said so, and the status line went on showing "Max 20x" because the cache had been written at
# 15:27 and stayed valid until 20:47. A wrong plan is not a cosmetic detail: the same
# percentage on Max 5x is worth a quarter. `-nt` costs one stat; the re-read (7 ms over 170 KB)
# only happens when the file has genuinely changed.
if [ -f "$tier_cache" ] && [ ! "$renew_conf" -nt "$tier_cache" ] \
   && [ ! "$HOME/.claude.json" -nt "$tier_cache" ]; then
    IFS=' ' read -r tier_until tier_label < "$tier_cache" 2>/dev/null
    [ -n "$tier_until" ] && [ "$now" -ge "$tier_until" ] 2>/dev/null && tier_label=""
fi
if [ -z "$tier_label" ]; then
    tier_raw=""
    [ -f "$renew_conf" ] && tier_raw=$(sed -n 's/^[[:space:]]*TIER[[:space:]]*=[[:space:]]*//p' "$renew_conf" 2>/dev/null | tail -1)
    if [ -z "$tier_raw" ] && [ -f "$HOME/.claude.json" ]; then
        # ~/.claude.json is written INDENTED: there is a space between the colon and the
        # value, and a `"key":"value"` pattern with no space never matches and never says so.
        tier_raw=$(sed -n 's/.*"organizationRateLimitTier"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$HOME/.claude.json" 2>/dev/null | head -1)
        # ULTRA CARRIES THE RATE TIER OF MAX 20X. Measured 2026-12-14 after a switch from
        # Max 5x to Ultra: `organizationRateLimitTier` went to `default_claude_max_20x` and
        # stayed there, so the plan was drawn as "Max 20x". The name of the plan is in
        # `planDisplayName` ("Ultra"), which Claude Code wrote only after a fresh /login.
        # It is read for ONE word, whole: any other value (absent, "Max", "Ultra Plus", a
        # future label) leaves the rate tier in charge, so every Max account is labelled
        # exactly as before. And only on the rate tier Ultra was measured with: the name is
        # written by a /login, and nothing says a later profile refresh rewrites it - a stale
        # "Ultra" next to a tier gone to max_5x is a downgrade, and the tier says so (Codex
        # review 2026-12-14). Ultra -> Max 20x keeps the tier and cannot be told apart until
        # the name changes: a limit, not a guess.
        _pk_pdn=$(sed -n 's/.*"planDisplayName"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$HOME/.claude.json" 2>/dev/null | head -1)
        _pk_pdn=$(printf '%s' "$_pk_pdn" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
        case "$tier_raw" in *max_20x*) [ "$_pk_pdn" = ultra ] && tier_raw="Ultra" ;; esac
        case "$tier_raw" in
            Ultra)     ;;
            *max_20x*) tier_raw="Max 20x" ;;
            *max_5x*)  tier_raw="Max 5x" ;;
            *pro*)     tier_raw="Pro" ;;
            *team*)    tier_raw="Team" ;;
            null|"")   tier_raw="" ;;
        esac
    fi
    if [ -n "$tier_raw" ]; then
        tier_label="$tier_raw"
        mkdir -p "$cache_dir" 2>/dev/null
        tmp_tier="${tier_cache}.$$"
        printf '%s %s' "$(( now + 21600 ))" "$tier_label" > "$tmp_tier" 2>/dev/null &&
            mv -f "$tmp_tier" "$tier_cache" 2>/dev/null
    fi
fi

# --- THE READINGS LOG: every new reading of the counters, one line each, kept ---
# Every other file under ~/.claude keeps only the LAST reading - per session, or the freshest
# one overall - so the question "what did the counter read just before and just after
# midnight?" has no answer the morning after. It had none on 2026-11-15: the first renewal on
# an unchanged plan (Max 5x -> Max 5x) happened at 00:15, the last surviving reading before it
# was 98% at 01:21 the day before, the first after it 6% at 09:11, and whether the renewal had
# restarted the weekly counter could only be guessed from how much 6% is. A plan CHANGE
# restarts it (measured 2026-09-03 and 2026-09-15); a plain renewal is the open question.
# So each reading that differs from the session's previous one (decided above, while that
# previous one still existed) appends a line here: when, which machine, which plan, both
# percentages and both deadlines. Read with `tail`, `grep 2026-12-15`, or any line tool.
# COST: a redraw that repeats its numbers - nearly all of them - pays one read of its own
# per-session file, above, and nothing here. A new reading pays a handful of processes
# (`hostname`, `date`, `wc`, `tr`), a few times a day per session.
# SIZE: past 2 MiB the log moves to `quota-readings.log.1`, replacing the previous one, and
# starts again. A busy month is ~0.3 MiB, so the two together cover several months.
# CONCURRENCY: appending needs no lock - one short line written with `>>` lands whole
# (O_APPEND). Rotating does: two sessions that both measured the old log as too big would
# otherwise rename it in turn, and the second rename would put the FRESH log over `.1`,
# destroying the archive (Codex review 2026-11-15). So the rename happens under a `mkdir`
# lock, after measuring again; a lock older than a minute belongs to a dead process.
# KNOWN LIMITS: a line that cannot be appended is not retried (the per-session file already
# holds the new reading); two windows writing the same session id alternate and log each
# alternation. Both are bounded by the rotation.
# Under the same answer as the per-session files: off unless PUBLISH_STATE=yes.
if [ "${_rl_journal:-no}" = yes ]; then
    _qr_log="$HOME/.claude/quota-readings.log"
    pk_qr_size() { _qr_size=$(wc -c < "$_qr_log" 2>/dev/null | tr -d ' '); }
    if [ -f "$_qr_log" ] && pk_qr_size && [ "${_qr_size:-0}" -gt 2097152 ] 2>/dev/null; then
        _qr_lock="$_qr_log.rotating"; _qr_held=no
        if mkdir "$_qr_lock" 2>/dev/null; then
            _qr_held=yes
        elif [ $(( _rl_now - $(pk_mtime "$_qr_lock") )) -gt 60 ] 2>/dev/null; then
            rmdir "$_qr_lock" 2>/dev/null; mkdir "$_qr_lock" 2>/dev/null && _qr_held=yes
        fi
        # Somebody else holding it is rotating right now: this line goes into whatever log
        # exists when it is appended, which is the point of not waiting.
        if [ "$_qr_held" = yes ]; then
            pk_qr_size
            [ "${_qr_size:-0}" -gt 2097152 ] 2>/dev/null && mv -f "$_qr_log" "$_qr_log.1" 2>/dev/null
            rmdir "$_qr_lock" 2>/dev/null
        fi
    fi
    _qr_host=$(hostname -s 2>/dev/null || hostname 2>/dev/null); _qr_host=${_qr_host// /_}
    _qr_plan=${tier_label:-unknown}; _qr_plan=${_qr_plan// /-}
    _qr_w7r=$(pk_date "$week_reset" '+%Y-%m-%dT%H:%M%z'); _qr_h5r=$(pk_date "$five_reset" '+%Y-%m-%dT%H:%M%z')
    { printf '%s host=%s plan=%s week=%s%% week_resets=%s five=%s%% five_resets=%s session=%s\n' \
        "$(pk_date "$_rl_now" '+%Y-%m-%dT%H:%M:%S%z')" "${_qr_host:--}" "$_qr_plan" \
        "${_qr_week:--}" "${_qr_w7r:--}" "${_qr_five:--}" "${_qr_h5r:--}" "${_rl_sid%%-*}" \
        >> "$_qr_log"; } 2>/dev/null
fi

# --- A plan that CHANGED: write down when, and on an upgrade move the billing anniversary ---
# The plan name follows the account on its own (above); the renewal date does not, it is a
# line typed into subscription.conf. Those two facts disagree the moment the plan changes,
# because of how Anthropic bills a change - measured on the receipts of one account:
#   - an UPGRADE is charged at once and RESTARTS the cycle from that instant. Receipt of
#     2026-08-03: "Max plan 20x" for "Aug 3 - Sep 3" and the unused days of the old plan
#     refunded pro rata; the anniversary moved from the 20th to the 3rd. A countdown left on
#     the old day would then be wrong for a whole month, and it is the countdown nobody
#     re-checks because it was right yesterday.
#   - a DOWNGRADE is scheduled and takes effect at the END of the cycle (2026-09-03, charged
#     at the old anniversary, 15:41 as before). Nothing to move.
# So: the plan last seen goes into ~/.claude/plan-seen; every change is appended to
# ~/.claude/plan-changes.log with the interval it must have happened in; and an upgrade
# rewrites RENEWAL_DAY and RENEWAL_TIME to the moment it was noticed.
# WHAT "NOTICED" MEANS. The change is seen when Claude Code next refreshes the account
# profile into ~/.claude.json, not when the card is charged: minutes later, sometimes hours.
# The exact minute is on the receipt e-mail, and the log line says so - the written time is
# an upper bound, honest to the minute it was measured, not to the minute it happened.
# A TIER= override in subscription.conf is a statement, not an observation: while it is
# there nothing is compared, so a hand-typed plan never fakes an upgrade.
# A missing plan-seen is the first sighting, and a first sighting is not a change: a fresh
# install must not rewrite anybody's renewal date on the strength of one reading.
plan_seen="$HOME/.claude/plan-seen"
plan_log="$HOME/.claude/plan-changes.log"
if [ -n "$tier_label" ] && [ -f "$HOME/.claude.json" ] \
   && ! { [ -f "$renew_conf" ] && grep -Eq '^[[:space:]]*TIER[[:space:]]*=' "$renew_conf" 2>/dev/null; }; then
    _ps_stamp=""; _ps_prev=""
    [ -f "$plan_seen" ] && IFS=' ' read -r _ps_stamp _ps_prev < "$plan_seen" 2>/dev/null
    # WHO WROTE "Max 20x" INTO plan-seen. Ultra shares the rate tier of Max 20x, and the name
    # that tells them apart is only in the profile after a /login: until then, this version too
    # reads an Ultra account as "Max 20x", and so did every version before it. So a move
    # Max 20x -> Ultra is a purchase only if the "Max 20x" before it was READ BY NAME; when it
    # was inferred from the tier, it is the same plan now named - a RELABEL: logged, nothing
    # moved (the purchase, if there was one, was logged under the old name with its renewal
    # time). `plan-seen.named` says that the profile carried a planDisplayName the last time
    # the plan was judged. Written and removed only by a redraw that JUDGED the plan: one that
    # lost the lock below has judged nothing (Codex review 2026-12-14). A Max account whose
    # profile has no name never gets the file: its files stay those of 1.4.20.
    # Known limit: a Max 20x account with no name that buys Ultra and only then gets a name
    # reads as a relabel - the log line says so, and the receipt has the minute.
    pk_mark_named() {
        if sed -n 's/.*"planDisplayName"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$HOME/.claude.json" 2>/dev/null | head -1 | grep -q '[^[:space:]]'; then
            [ -f "$plan_seen.named" ] || : > "$plan_seen.named" 2>/dev/null
        else
            rm -f "$plan_seen.named" 2>/dev/null
        fi
    }
    _ps_known=no
    [ -f "$plan_seen.named" ] && _ps_known=yes
    case "$_ps_stamp" in *[!0-9]*|"") _ps_stamp=""; _ps_prev="" ;; esac
    if [ -z "$_ps_prev" ]; then
        { printf '%s %s\n' "$now" "$tier_label" > "$plan_seen.tmp.$$" \
            && mv -f "$plan_seen.tmp.$$" "$plan_seen"; } 2>/dev/null
        pk_mark_named
    elif [ "$_ps_prev" != "$tier_label" ]; then
        # One redraw at a time. Several sessions redraw within the same second, and each
        # would otherwise log the same change and rewrite the same file. A lock nobody
        # released within a minute belongs to a dead process and is taken over; a lock
        # somebody else holds means "handled" - this redraw simply moves on.
        _ps_lock="$HOME/.claude/.plan-seen.lock"
        _ps_held=no
        if mkdir "$_ps_lock" 2>/dev/null; then
            _ps_held=yes
        elif [ -d "$_ps_lock" ] && [ $(( now - $(pk_mtime "$_ps_lock") )) -gt 60 ] 2>/dev/null; then
            _ps_dead="$_ps_lock.dead.$$"
            mv "$_ps_lock" "$_ps_dead" 2>/dev/null && rm -rf "$_ps_dead" 2>/dev/null
            mkdir "$_ps_lock" 2>/dev/null && _ps_held=yes
        fi
        if [ "$_ps_held" = yes ]; then
            # Written FIRST: whatever fails below, the change is never noticed twice.
            { printf '%s %s\n' "$now" "$tier_label" > "$plan_seen.tmp.$$" \
                && mv -f "$plan_seen.tmp.$$" "$plan_seen"; } 2>/dev/null
            pk_mark_named
            # Pro < Max 5x < Max 20x < Ultra. Anything else (Team, an unknown label) has no
            # rank, and a move with no rank on one side is logged and moves nothing.
            pk_plan_rank() {
                case "$1" in Ultra) echo 4 ;; "Max 20x") echo 3 ;; "Max 5x") echo 2 ;; Pro) echo 1 ;; *) echo 0 ;; esac
            }
            _ps_from=$(pk_plan_rank "$_ps_prev"); _ps_to=$(pk_plan_rank "$tier_label")
            _ps_kind="change"
            if [ "$_ps_from" -gt 0 ] && [ "$_ps_to" -gt 0 ]; then
                if [ "$_ps_to" -gt "$_ps_from" ]; then _ps_kind="upgrade"; else _ps_kind="downgrade"; fi
            fi
            # A -> B -> A INSIDE AN HOUR IS ONE PLAN READ TWICE, NOT TWO CHANGES. The log is
            # appended only on a change, so its age is the age of the last one; if that one
            # went the other way and is younger than an hour, this "upgrade" is the reading
            # snapping back. It is logged as a bounce and moves nothing: the anniversary was
            # rewritten to the wrong day six times on 2026-09-17 by exactly this pattern,
            # before the cache key above was repaired. A real upgrade is never preceded by a
            # downgrade minutes earlier - a downgrade takes effect at the end of the cycle.
            if [ "$_ps_kind" = upgrade ] && [ -f "$plan_log" ] \
               && [ $(( now - $(pk_mtime "$plan_log") )) -lt 3600 ] 2>/dev/null; then
                _ps_back=$(tail -n 1 "$plan_log" 2>/dev/null \
                    | sed -n 's/^[^ ]* [^ ]* \(.*\) -> \(.*\) (last seen.*/\1 -> \2/p')
                [ "$_ps_back" = "$tier_label -> $_ps_prev" ] && _ps_kind="bounce"
            fi
            # After the bounce: a snap-back is a bounce whatever the name says.
            [ "$_ps_kind" = upgrade ] && [ "$_ps_known" = no ] && [ "$_ps_prev" = "Max 20x" ] \
                && [ "$tier_label" = Ultra ] && _ps_kind="relabel"
            _ps_day=$(pk_date "$now" '+%-d')
            _ps_hhmm=$(pk_date "$now" '+%H:%M')
            _ps_iso=$(pk_date "$now" '+%Y-%m-%dT%H:%M:%S%z')
            _ps_last=$(pk_date "$_ps_stamp" '+%Y-%m-%dT%H:%M:%S%z')
            _ps_moved="billing anniversary kept"
            [ "$_ps_kind" = relabel ] && _ps_moved="same plan, now read by name; nothing moved - if it was a purchase, take RENEWAL_DAY and RENEWAL_TIME from the receipt"
            # Only the monthly form is moved. A fixed RENEWAL= date is a yearly plan, whose
            # cycle an upgrade does not restart the same way - that one stays hand-written.
            if [ "$_ps_kind" = upgrade ] && [ -n "$_ps_day" ] && [ -n "$_ps_hhmm" ] \
               && ! { [ -f "$renew_conf" ] && grep -Eq '^[[:space:]]*RENEWAL[[:space:]]*=' "$renew_conf" 2>/dev/null; }; then
                # The two lines are REPLACED where they stand, or appended when absent, and
                # every earlier note of this kind is dropped so that two upgrades leave one
                # note, not a pile. Through a temporary file: a status line killed mid-write
                # must not leave a half-written configuration behind.
                _ps_tmp="$renew_conf.tmp.$$"
                { [ -f "$renew_conf" ] && cat "$renew_conf"; } 2>/dev/null \
                | awk -v day="$_ps_day" -v hhmm="$_ps_hhmm" -v iso="$_ps_iso" -v from="$_ps_prev" -v to="$tier_label" '
                    /^[[:space:]]*RENEWAL_DAY[[:space:]]*=/  { if (!d) { print "RENEWAL_DAY=" day; d=1 }; next }
                    /^[[:space:]]*RENEWAL_TIME[[:space:]]*=/ { if (!t) { print "RENEWAL_TIME=" hhmm; t=1 }; next }
                    /^# pacekeeper: / { next }
                    { print }
                    END {
                        if (!d) print "RENEWAL_DAY=" day
                        if (!t) print "RENEWAL_TIME=" hhmm
                        print "# pacekeeper: " iso " upgrade " from " -> " to " restarted the cycle; day and time set to when it was noticed. The receipt e-mail has the exact minute - correct RENEWAL_TIME from there."
                    }' > "$_ps_tmp" 2>/dev/null \
                && mv -f "$_ps_tmp" "$renew_conf" 2>/dev/null \
                && _ps_moved="RENEWAL_DAY=$_ps_day RENEWAL_TIME=$_ps_hhmm written"
                rm -f "$_ps_tmp" 2>/dev/null
            fi
            printf '%s %s %s -> %s (last seen as %s at %s; %s)\n' \
                "$_ps_iso" "$_ps_kind" "$_ps_prev" "$tier_label" "$_ps_prev" "${_ps_last:-?}" "$_ps_moved" \
                >> "$plan_log" 2>/dev/null
            rmdir "$_ps_lock" 2>/dev/null
        fi
    elif [ $(( now - _ps_stamp )) -ge 300 ] 2>/dev/null; then
        # Same plan: the stamp is refreshed now and then, so that the "last seen" bound on
        # a future change stays tight without rewriting the file on every redraw.
        pk_mark_named
        { printf '%s %s\n' "$now" "$tier_label" > "$plan_seen.tmp.$$" \
            && mv -f "$plan_seen.tmp.$$" "$plan_seen"; } 2>/dev/null
    fi
fi

# --- The BILLING countdown ---
# On renewal day "today" is not enough: the charge has a precise time (the anniversary of the
# instant the cycle was born, readable from the timestamp on the Stripe receipts), and knowing
# whether ten hours or twenty minutes are left changes what you do in the meantime.
# RENEWAL_TIME=HH:MM in subscription.conf. Without that line it behaves as it did before.
if [ -n "$renew_days" ] || [ -n "$tier_label" ]; then
    renew_when=""
    # The time arrives already validated, from the one parser that owns this file, and is
    # checked again here because a cache file can be hand-edited or left over from an older
    # version. The check is not politeness: an arithmetic expansion that fails does not just
    # skip its own line, it ABANDONS THE WHOLE ENCLOSING COMPOUND. Measured 2026-09-03 with
    # RENEWAL_TIME=ab:cd - `10#ab` printed a bash error onto the terminal and every line
    # after it inside this `if`, `renew_block` included, never ran: the plan and the charge
    # vanished from the status line together, and nothing said why.
    renew_short=""
    renew_time="$renew_hhmm"
    case "$renew_time" in
        [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) ;;
        *) renew_time="" ;;
    esac
    if [ -n "$renew_time" ] && [ "$renew_days" -le 1 ] 2>/dev/null; then
        _rt=$(( midnight_ts + renew_days * 86400 + 10#${renew_time%%:*} * 3600 + 10#${renew_time##*:} * 60 ))
        if [ "$_rt" -gt "$now" ]; then
            renew_when="${T_IN} $(fmt_dh $(( _rt - now )))"
            renew_short="-$(fmt_dh $(( _rt - now )))"
        fi
    fi
    if [ -z "$renew_when" ] && [ -n "$renew_days" ]; then
        case "$renew_days" in
            0) renew_when="$T_TODAY";    renew_short="$T_TODAY" ;;
            1) renew_when="$T_TOMORROW"; renew_short="$T_TOMORROW" ;;
            *) renew_when="${T_IN} ${renew_days}${T_DAY}"; renew_short="-${renew_days}${T_DAY}" ;;
        esac
    fi
    # NO WORDS AROUND THE PLAN AND THE CHARGE. Ema, 2026-11-20: line two keeps growing, and
    # `abbonamento Max 5x · addebito tra 25g` spent twenty-five columns on two labels. Now it
    # reads `Max 5x (-25g)`: the countdown to the charge in brackets on the plan, like the
    # pace on the quota blocks; `(oggi)` and `(domani)` stay words, and inside the last day it
    # counts hours, `(-5h 12m)`. With no plan name known there is nothing for a bare bracket
    # to hang on, so the charge keeps its label: `addebito tra 25g`.
    renew_block="${GRAY}"
    if [ -n "$tier_label" ]; then
        renew_block="${renew_block}${CYAN}${tier_label}${GRAY}"
        # With no renewal date configured the charge is not mentioned at all: better a block
        # with only the plan in it than an empty bracket.
        if [ -n "$renew_short" ]; then
            if [ "$renew_days" -le 1 ] 2>/dev/null; then
                renew_block="${renew_block} ${GIT_GREEN}(${renew_short})${GRAY}"
            else
                renew_block="${renew_block} (${renew_short})"
            fi
        fi
    elif [ -n "$renew_when" ]; then
        if [ "$renew_days" -le 1 ] 2>/dev/null; then
            renew_block="${renew_block}${T_BILL} ${GIT_GREEN}${renew_when}${GRAY}"
        else
            renew_block="${renew_block}${T_BILL} ${renew_when}"
        fi
    fi
fi

# Assembling line 2: whichever blocks exist, separated by a vertical bar - and folded onto
# further lines when the terminal is not wide enough to hold them.
#
# WHY IT HAS TO FOLD. Claude Code TRUNCATES a status line that overruns the width, it does
# not wrap it, so the blocks on the right simply stop existing. Reported on 2026-09-04 from
# a Mac whose owner keeps a large font: the subscription block was off the edge and nobody
# could have known it was there.
#
# A BLOCK IS NEVER SPLIT. It moves to the next line whole - half a countdown is worse than
# a second row.
#
# WHERE THE WIDTH COMES FROM. Not from the payload: there is no width field in it (checked
# against the JSON documentation inside the 2.1.260 binary). $COLUMNS is not exported to a
# hook either. The controlling terminal is the only source, and a process that has none
# folds NOTHING rather than guessing - the old single line is the fallback, so a machine
# where this cannot be asked behaves exactly as before.
pk_cols() {
    # $COLUMNS FIRST, and on Claude Code it is the answer: measured on 2026-09-04 by
    # recording what this function saw across four live sessions - 152, 195, 273, each the
    # real width of its own pane. So the common case costs nothing at all, no process.
    # `stty` stays as the fallback for whatever else ends up running this file.
    local c=""
    c=${COLUMNS:-}
    if [ -z "$c" ]; then
        c=$( { stty size < /dev/tty; } 2>/dev/null )
        c=${c##* }
    fi
    case "$c" in ''|*[!0-9]*) c="" ;; esac
    # Below about twenty columns there is no layout to speak of, and a bogus small number
    # would put every block on a line of its own.
    [ -n "$c" ] && [ "$c" -ge 20 ] 2>/dev/null || c=""
    printf '%s' "$c"
}

# The visible width of a block: the colour escapes are bytes on the wire and zero columns
# on the screen. `${#s}` counts CHARACTERS, not bytes, so the box-drawing bar and the
# accented labels count as the one column they occupy.
#
# UNDER LC_ALL=C `${#}` COUNTS BYTES, and that is not a corner case: Claude Code hands its
# own environment to every render, and a session started from a shell that exports LC_ALL=C
# runs the status line under it (measured 2026-11-15: a live `claude` process with LC_ALL=C
# beside LANG=it_IT.UTF-8). Every bar cell, every `│`, every accented letter then weighed two
# or three columns, a Japanese glyph six, and the line folded long before the edge - the
# Japanese line 2 broke at 200 columns while needing about 120. So the measurement switches
# to a UTF-8 character type for its own duration: a `local LC_ALL` is restored on return
# (checked on bash 3.2 and 5.3), the function runs no command, and nothing else in the script
# sees the change. C.UTF-8 keeps every other C convention; on a system that has neither it
# nor en_US.UTF-8 the old overestimate stays, which folds early and never truncates.
_pk_g='日'
PK_WIDTH_LOC=""
if [ "${#_pk_g}" -ne 1 ]; then
    pk_try_loc() { { local LC_ALL=$1; } 2>/dev/null; [ "${#_pk_g}" -eq 1 ]; }
    for _pk_l in C.UTF-8 en_US.UTF-8; do
        pk_try_loc "$_pk_l" && { PK_WIDTH_LOC=$_pk_l; break; }
    done
fi
pk_visible() {
    [ -n "$PK_WIDTH_LOC" ] && { local LC_ALL=$PK_WIDTH_LOC; } 2>/dev/null
    local _s=${1//$'\033'\[*([0-9;])m/}
    # Kana and CJK ideographs take TWO columns each and `${#}` counts them as one, so a
    # Japanese or Chinese line measured by characters alone overruns the edge by one column
    # per glyph - and past the edge Claude Code cuts, it does not wrap. Each wide glyph is
    # counted twice.
    local _wide=${_s//[^぀-ゟ゠-ヿ一-鿿]/}
    printf '%s' "$(( ${#_s} + ${#_wide} ))"
}

# SWITCHED OFF HERE, AFTER THE ARITHMETIC. A hidden window is still measured: the restart
# detection, the shared reading and the published numbers do not depend on what is drawn.
# The pace of the week is part of the week, and goes with it.
pk_off context && context_info=""
pk_off 5h && five_block=""
pk_off 7d && { week_block=""; week_block_noshare=""; week_pace_block=""; }
pk_off billing && renew_block=""

sep="${GRAY}   │   "
_sep_w=7          # "   │   " on screen
_indent="  "
_cols=$(pk_cols)

# --- THE DAILY SHARE IS THE FIRST THING TO GO WHEN THE TERMINAL IS NARROW ---
# `(today still 7.8% of 23.2%)` makes the seven-day block about 66 columns on its own, and a
# block is never folded in half: past the right edge it is cut, not wrapped. So on a terminal
# narrower than the full block the yardstick is dropped and the bracket goes back to
# `(today still 7.8%)`, which is what it printed before 1.4.0. Same rule as the pace below:
# an unknown width means room, and the full form stays.
if [ -n "${week_block_noshare:-}" ] && [ "$_cols" -gt 0 ] 2>/dev/null \
   && [ "$(pk_visible "${_indent}${week_block}")" -gt "$_cols" ] 2>/dev/null; then
    week_block="$week_block_noshare"
fi

# --- WITH THE WEEKLY BAR, THE PACE BRACKET IS KEPT ON THE BLOCK BEFORE THE BAR IS ---
# The bar (no five-hour window only) costs twenty-one columns that repeat, as a picture, what
# the figures already say. So on a narrow terminal the order of what goes is: the daily share,
# then the bar, and only then is the pace bracket sent to a block of its own. Decided before
# the two rules above and below, which then find nothing more to do. Max never gets here.
if [ -n "${week_bar:-}" ] && [ -n "$week_block" ] && [ "$_cols" -gt 0 ] 2>/dev/null; then
    _wb_bare=${week_block_noshare/" ${week_bar}${GRAY}"/}
    _wb_pick=""
    for _wb_c in "$week_block" "$week_block_noshare" "$_wb_bare"; do
        if [ "$(pk_visible "${_indent}${_wb_c}${week_pace_paren:+ $week_pace_paren}")" -le "$_cols" ] 2>/dev/null; then
            _wb_pick=$_wb_c; break
        fi
    done
    week_block=${_wb_pick:-$_wb_bare}
    week_block_noshare=$_wb_bare
fi

# --- THE SEVEN-DAY PACE GOES IN BRACKETS, LIKE THE FIVE-HOUR ONE, WHENEVER IT FITS ---
# Ema, 2026-09-05: «l'informazione e' concettualmente analoga, quindi anche graficamente deve
# apparire nella stessa maniera». He is right, and the block of its own was never a design
# choice — it was a workaround for a width limit.
#
# But the two are not the same length. The five-hour block carries ONE bracket group; the
# seven-day block already carries one (`oggi oltre di 10,7%`), and a second takes the line to
# about 69 columns. A block is never folded in half, so a block that does not fit is a block
# that gets TRUNCATED — and on this status line truncated means gone, not ugly.
#
# So the choice is not "inline or separate", it is: inline when there is room, separate only
# when there is not. The decision must be taken HERE and not where the block is built, because
# only here is the terminal width known.
if [ -n "$week_pace_block" ] && [ -n "$week_block" ] && [ -n "${week_pace_bare:-}" ]; then
    _merged="${week_block} ${week_pace_paren}"
    # AN UNKNOWN WIDTH MEANS ROOM, NOT ABSENCE OF ROOM. With no usable width nothing folds at
    # all (see W7: the old single line is kept unchanged), so a line that will not be split has
    # nothing to gain from splitting this figure off — and treating "I could not measure" as
    # "it does not fit" made the standalone form appear on the very terminals that had the most
    # space. Measured immediately after installing, 2026-09-05: piped with no tty, the figure
    # came out as its own block on a line that was never going to fold.
    if [ "$_cols" -le 0 ] 2>/dev/null \
       || [ "$(pk_visible "${_indent}${_merged}")" -le "$_cols" ] 2>/dev/null; then
        week_block="$_merged"
        week_pace_block=""
    fi
fi

rate_info=""; _cur=""; _cur_w=0
for blk in "$five_block" "$week_block" "$week_pace_block" "$renew_block"; do
    [ -z "$blk" ] && continue
    _w=$(pk_visible "$blk")
    if [ -z "$_cur" ]; then
        _cur="${_indent}${blk}"; _cur_w=$(( ${#_indent} + _w ))
    elif [ -n "$_cols" ] && [ $(( _cur_w + _sep_w + _w )) -gt "$_cols" ]; then
        rate_info="${rate_info}${_cur}${RESET}
"
        _cur="${_indent}${blk}"; _cur_w=$(( ${#_indent} + _w ))
    else
        _cur="${_cur}${sep}${blk}"; _cur_w=$(( _cur_w + _sep_w + _w ))
    fi
done
[ -n "$_cur" ] && rate_info="${rate_info}${_cur}${RESET}"

# Assembling line 3: the bmad-loop run, on a line of its own.
# It used to ride at the end of line 2, after the two quota windows and the renewal
# countdown. Three blocks and two separators come first, so by the time the run gets its
# turn the text is past the width of an ordinary terminal: it wraps, or the terminal cuts
# it, and the one block that changes minute by minute is the one you cannot read. Its own
# line costs a row only while a run exists - with no run, `bmad_info` is empty and nothing
# is printed, exactly as before.
# The update notice rides the same line, and MAKES THE LINE APPEAR when there is no run
# (Ema, 2026-09-05: option A). A notice that only showed during a run would be nearly
# invisible - you do not upgrade anything mid-run - and it would go unseen for as long as
# no run happens to be in flight. With neither a run nor an update the line still does not
# exist at all, which is the whole "least invasive" request.
# The notice comes in three widths (see pk_upd_text): the widest one that fits is used, and
# an unknown width means room, as everywhere else on these lines.
bmad_info=""
for _bu in "$bmad_upd" "$_bu_mid" "$_bu_short"; do
    if [ -n "$bmad_block" ] && [ -n "$_bu" ]; then
        bmad_info="  ${bmad_block}${GRAY} · ${_bu}${RESET}"
    elif [ -n "$bmad_block" ]; then
        bmad_info="  ${bmad_block}${RESET}"
    elif [ -n "$_bu" ]; then
        bmad_info="  ${GRAY}${_bu}${RESET}"
    fi
    [ -z "$_bu" ] && break
    [ "$_cols" -gt 0 ] 2>/dev/null || break
    [ "$(pk_visible "$bmad_info")" -le "$_cols" ] 2>/dev/null && break
done

# --- Session cost, computed from the transcript ---
# NOTE: this is a THEORETICAL "as-if pay-per-use" cost, summed from the transcript tokens at
# list API prices. For Claude.ai subscribers (Pro/Max) the figure does NOT correspond to money
# changing hands: requests included in the plan cost nothing, and the status line hook exposes
# no field carrying the real amount of any extra/overage credits consumed. For that reason,
# when a subscription is detected (rate_limits present), the theoretical cost is hidden rather
# than shown misleadingly; it stays visible only for a pure pay-per-use API key, where it
# really is what the session cost.
cost_info=""
if ! pk_off cost && [ "$is_subscriber" = false ] && [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ] && [ -f "$transcript_path" ]; then
    # Quoted heredoc, for the reason written over the renewal block.
    cost=$(python3 - "$transcript_path" 2>/dev/null <<'PY' || echo "0"
import json, sys

PRICING = {
    'claude-opus-4-8':       {'in': 15.0,  'out': 75.0,  'cw': 18.75, 'cr': 1.50},
    'claude-opus-4-7':       {'in': 15.0,  'out': 75.0,  'cw': 18.75, 'cr': 1.50},
    'claude-sonnet-4-6':     {'in': 3.0,   'out': 15.0,  'cw': 3.75,  'cr': 0.30},
    'claude-sonnet-4-5':     {'in': 3.0,   'out': 15.0,  'cw': 3.75,  'cr': 0.30},
    'claude-haiku-4-5':      {'in': 0.80,  'out': 4.0,   'cw': 1.0,   'cr': 0.08},
    'claude-haiku-4-0':      {'in': 0.80,  'out': 4.0,   'cw': 1.0,   'cr': 0.08},
}
DEFAULT = {'in': 3.0, 'out': 15.0, 'cw': 3.75, 'cr': 0.30}

total = 0.0
unknown = False
try:
    with open(sys.argv[1]) as f:
        for line in f:
            try:
                d = json.loads(line)
                if d.get('type') != 'assistant':
                    continue
                msg = d.get('message', {})
                model = msg.get('model', '')
                usage = msg.get('usage', {})
                # An unknown model used to be priced as Sonnet, which understates a
                # more expensive one by multiples. A cost that is silently wrong is
                # worse than no cost at all, so an unrecognised model abandons the sum.
                # It has to abandon it from OUT HERE: raising inside the per-line try
                # was caught by the handler two lines down, so the unknown model was
                # merely skipped and the sum was printed anyway. Measured 2026-09-03:
                # one known message and one unpriced model showed $15.00 for a
                # transcript worth over a thousand - the exact failure the comment
                # above says is worse than printing nothing.
                p = next((v for k, v in PRICING.items() if k in model), None)
                if p is None:
                    unknown = True
                    break
                total += (
                    usage.get('input_tokens', 0) * p['in'] +
                    usage.get('output_tokens', 0) * p['out'] +
                    usage.get('cache_creation_input_tokens', 0) * p['cw'] +
                    usage.get('cache_read_input_tokens', 0) * p['cr']
                ) / 1_000_000
            except Exception:
                pass
except Exception:
    pass
if unknown:
    sys.exit()
print(f'{total:.4f}')
PY
)

    formatted=$(python3 - "$cost" 2>/dev/null <<'PY'
import sys
c = float(sys.argv[1])
if c > 0.0001:
    print(f'${c:.4f}' if c < 0.01 else f'${c:.2f}')
PY
)
    [ -n "$formatted" ] && cost_info=" ${GRAY}≈${formatted}${RESET}"
fi

# --- The plan-in-flight marker: "gear 2/3 · 4/9" ---
# WHY. A long job lives in a REGISTER on disk (`PLAN.md`), not in the conversation: whoever
# picks the work back up has to read that. But a file nobody looks at gets forgotten, so the
# register shows its face here: pieces closed over pieces total, and inside the current piece,
# tasks done over tasks total. Always in view, without having to ask for it.
#
# WHAT IT READS, and why in this particular way:
#   ~/.claude/plans/piani-in-corso/*/{PIANO.md,PLAN.md} — one file per folder, and when both
#   are present PIANO.md wins. Among those whose preamble declares the register OPEN, the LAST
#   one in alphabetical path order wins. Normally there is exactly ONE and the rule never shows
#   itself. If two were open at once the bar would still show only one - alphabetical order is
#   NOT chronological when the names carry different prefixes, so the place to see ALL the open
#   registers is a tool that lists them rather than picking one.
#
#   The numbers are ALREADY WRITTEN in the register (`## Piece 1 — Hygiene *(9/9)*`): that is
#   what gets read, the rows are not recounted. But recognising a piece does NOT depend on its
#   title, so renaming a piece breaks nothing: a `##` is a piece if it carries a `*(x/y)*`
#   counter OR if it has at least one task row underneath. And a task row is a table row in
#   which ONE WHOLE field, once spaces, backticks, bold and case are stripped, is a known state
#   - in Italian or in English (`fatto`/`done`/tick, `da fare`/`todo`, `in corso`/`in progress`,
#   `bloccato`/`blocked`, `parcheggiato`/`parked`, and more; the full list lives in the awk
#   functions isdone()/isopen()). A TICK LIST `- [x]` / `- [ ]` counts too, which is how a plan
#   gets written in English nine times out of ten.
#   The comparison stays on the WHOLE field, and that is where the safety is: a cell that
#   CONTAINS the word inside a sentence does not count. The column index is never looked at, so
#   reordering columns or adding a row moves nothing. If the piece has a counter the counter
#   wins; if it has none its rows are counted (the case of a piece just added, whose total
#   nobody has written yet).
#   A section heading with no counter and no task rows (something like "What NOT to do") is not
#   a piece and does not enter the count.
#
#   Current piece = the FIRST piece, in file order, not yet complete.
#
# IT FAILS SILENTLY, always. Register missing, malformed, plan closed, awk not understanding:
# the segment simply does not appear, and the bar prints exactly what it printed before.
# A status line that prints an error is a status line that gets switched off.
#
# IT TOUCHES NOTHING THIS SCRIPT WRITES. This bar is the only place some of that data exists,
# and other guards read it from there: `context-usage/<sid>.json`, `rate-limits.json` plus
# `rate-limits.d/`, and `quota-state`. This block is READ-ONLY on a fourth file, sits after all
# of those writes, and shares no variable with them.
#
# TWO FILTERS, added 2026-08-24: a register finished a day earlier went on occupying the bar in
# every session, including the ones that had nothing to do with that plan.
#
#   1) SCOPE (optional). If the register's preamble carries a line
#      `**Scope:** /path/one, /path/two` (or `**Ambito:**`), the segment appears ONLY when the
#      session's working directory sits inside one of those paths. Without that line nothing
#      changes: it shows up everywhere, as before.
#      WHY THE FOLDER AND NOT THE SESSION. The bar knows perfectly well which session it is in
#      - the identifier is the transcript filename, and this script already uses it twice
#      further up. But tying a register to a session does exactly the opposite of the intended
#      good: that identifier changes at every /clear, and the session that MUST see the
#      reminder is precisely the one that opens after the /clear. The folder, on the other
#      hand, stays.
#
#   2) FADING OUT ON COMPLETION. When the segment reads `complete`, the information has been
#      read and is no longer needed: after CC_PLAN_DONE_FADE_MIN minutes (10 by default; 0
#      disables it) it disappears. The moment of completion is NOT taken from the file's mtime:
#      a `chore: sync`, a `git checkout` or one retouched line of prose push that back to
#      today, and the segment would resurrect itself (measured 2026-08-24: a register sitting
#      at 31/31 for a day, with an mtime from nine minutes earlier). So a MARK is written the
#      first time the bar sees that plan complete, under ~/.claude/state/plan-fade/. The mark
#      is born with the mtime of that moment, so a plan that finished a day ago disappears at
#      once instead of granting itself another ten minutes; and if a task is reopened the mark
#      is deleted, so the countdown starts again at the next completion.
#      It is the only write this block performs, in a folder of its own that nobody else
#      reads: the four files listed above stay untouched.
plan_info=""
# The register may be called PIANO.md or PLAN.md. A plan written in English must not vanish
# from the bar because of the FILE NAME: that is exactly how the segment went silent on
# 2026-08-31 over an open, active plan, without raising any error.
# When a folder contains BOTH, PIANO.md wins, so the same plan is not counted twice and the
# result does not depend on the order of the glob.
_plan_files=()
for _pd in "$HOME"/.claude/plans/piani-in-corso/*/; do
    pk_off plan && break
    [ -d "$_pd" ] || continue
    for _pn in PIANO.md PLAN.md; do
        if [ -f "$_pd$_pn" ]; then _plan_files+=("$_pd$_pn"); break; fi
    done
done

# --- Filter 1: declared scope ---
if [ -e "${_plan_files[0]}" ]; then
    _plan_kept=()
    for _pf in "${_plan_files[@]}"; do
        [ -f "$_pf" ] || continue
        _scope=$(sed -n '1,15p' "$_pf" 2>/dev/null \
                 | sed -nE 's/.*\*\*(Ambito|Scope):\*\*[[:space:]]*([^*]*).*/\2/p' | head -1)
        # Fallback for the line written without bold, or with the bold placed
        # differently: two simple expressions instead of one clever one.
        if [ -z "$_scope" ]; then
            _scope=$(sed -n '1,15p' "$_pf" 2>/dev/null \
                     | sed -nE 's/^[[:space:]]*\**[[:space:]]*(Ambito|AMBITO|ambito|Scope|SCOPE|scope)[[:space:]]*\**[[:space:]]*:[[:space:]]*\**[[:space:]]*(.*)$/\2/p' \
                     | head -1)
            _scope=${_scope%%\*\**}
        fi
        if [ -n "$_scope" ]; then
            _in_scope=0
            _ifs_old=$IFS; IFS=','
            for _s in $_scope; do
                IFS=$_ifs_old
                _s="${_s//\`/}"
                _s="${_s#"${_s%%[![:space:]]*}"}"; _s="${_s%"${_s##*[![:space:]]}"}"
                [ -z "$_s" ] && { IFS=','; continue; }
                case "$_s" in "~"*) _s="$HOME${_s#\~}" ;; esac
                while [ "${_s%/}" != "$_s" ]; do _s="${_s%/}"; done
                [ -n "$_s" ] && case "$cwd/" in "$_s"/*) _in_scope=1 ;; esac
                IFS=','
            done
            IFS=$_ifs_old
            [ "$_in_scope" = 1 ] || continue
        fi
        _plan_kept+=("$_pf")
    done
    if [ ${#_plan_kept[@]} -gt 0 ]; then
        _plan_files=("${_plan_kept[@]}")
    else
        _plan_files=()
    fi
fi

if [ ${#_plan_files[@]} -gt 0 ] && [ -e "${_plan_files[0]}" ]; then
    _plan_raw=$(awk '
        # --- The vocabulary of states --------------------------------------
        # A table field counts as a task DONE or a task OPEN.
        # Italian and English together, case ignored, backticks and bold
        # stripped before the comparison: a register is written by a person,
        # and the bar must not disappear over a word in the other language.
        # The comparison stays on the WHOLE field, which is where the safety
        # is: a cell that CONTAINS the word "done" in a sentence does not count.
        function isdone(s) {
            return s ~ /^(fatto|fatta|fatti|fatte|done|completo|completa|completato|completata|completed|complete|finito|finita|finished|chiuso|chiusa|closed|risolto|risolta|resolved|merged)$/ \
                || s == "\342\234\205" || s == "\342\234\224" || s == "\342\234\223"
        }
        function isopen(s) {
            return s ~ /^(da fare|dafare|todo|to do|to-do|pending|aperto|aperta|open|in corso|in-corso|incorso|in progress|in-progress|inprogress|wip|doing|running|bloccato|bloccata|blocked|fermo|ferma|stuck|parcheggiato|parcheggiata|parked|rinviato|rinviata|deferred|postponed|in revisione|in review|da rivedere|review|da verificare|fallito|fallita|failed)$/
        }
        function norm(s) {
            gsub(/[`*_~]/, "", s)
            gsub(/^[ \t]+/, "", s); gsub(/[ \t]+$/, "", s)
            return tolower(s)
        }
        function endpiece(   d, t) {
            if (!inpiece) return
            inpiece = 0
            # The ROWS are the ground truth; the counter in the heading is a hand-kept
            # summary, and it goes stale. Measured 2026-08-22: the heading said 0/4 while a
            # row already read `done`. So rows first, the heading only as a fallback for a
            # piece that has none.
            if (r_t > 0)      { d = r_d; t = r_t }
            else if (h_t > 0) { d = h_d; t = h_t }
            else              { return }
            np++
            td += d; tt += t          # totale su TUTTO il piano
            if (d >= t) nd++
            else if (!sel) { sel = 1; sd = d; st = t; si = idx }
        }
        function newfile() {
            endpiece()
            # The TOTAL COMES FIRST, because it is the number people say out loud
            # ("30 out of 31"). This used to show only pieces plus the current piece, and
            # those two matched nothing anybody ever said: on 2026-08-22 they were read as
            # an indicator lagging behind, which was a reasonable reading.
            # Shape: <done>/<total> · p<piece number> <done>/<total>
            # The `!sel` branch is NOT a detail: without it, at the exact moment the last
            # row turns `done` the segment DISAPPEARS, because there is no incomplete piece
            # left to show. A bar that empties itself reads as "something broke", not as
            # "finished". Found on 2026-08-22 by testing the reaction in both directions,
            # not by reading the code.
            # An OPEN, incomplete plan always beats a complete one, whatever the alphabetical
            # order of the folders. The LAST file of the glob used to win: on 2026-08-25 a
            # register with 5 tasks still to do was INVISIBLE because a folder sorting after
            # it held a finished plan, whose "complete" overwrote the segment and then faded
            # away on its own by the fade rule. Result: an empty bar with open work in it.
            # Between two incomplete plans, the first wins.
            if (open && np > 0) {
                if (sel && out_inc) { }
                else if (!sel && out != "") { }
                else {
                if (sel) { out = td "/" tt " · p" si " " sd "/" st; out_inc = 1 }
                else     out = td "/" tt " · completo"
                # The file NAME comes out alongside the segment: it is needed downstream
                # for the completion mark, which is per-register. `curfile` is the file just
                # finished, not the one about to begin, because newfile() is called BEFORE it
                # is reassigned (and in END it is not reassigned at all).
                outfile = curfile
                }
            }
            open = 0; seenh = 0; np = 0; nd = 0; sel = 0; sd = 0; st = 0
            inpiece = 0; h_d = 0; h_t = 0; r_d = 0; r_t = 0; idx = 0
            td = 0; tt = 0; si = 0
        }
        FNR == 1 { newfile(); curfile = FILENAME }

        # --- Is the register OPEN? ----------------------------------------
        # This used to look for EXACTLY `**Stato:**` with `in corso` between
        # backticks. Changed on 2026-08-31: a register written in English, or
        # with a comma out of place, still has to show up.
        # The label can now be Stato/Status/State with or without bold, and the
        # value counts in Italian or English, quoted or not, case ignored.
        !seenh && tolower($0) ~ /(stato|status|state)[*_ \t]*:/ {
            _l = tolower($0)
            if (match(_l, /(stato|status|state)[*_ \t]*:/)) {
                _v = substr($0, RSTART + RLENGTH)
                # The bold that CLOSES the label goes first: without that,
                # "**Status:** `in progress`" was truncated to zero characters
                # by the rule below, and an open register came out as closed -
                # a silent bar over live work.
                sub(/^[*_ \t]+/, "", _v)
                # The separator has to be written LITERALLY. In this awk (BWK
                # 20200816) an octal escape works inside a string but NOT inside
                # a regular expression: measured 2026-08-31, sub(/\\302\\267.*$/)
                # makes 0 substitutions while sub(/·.*$/) makes 1.
                sub(/·.*$/, "", _v)
                sub(/\|.*$/, "", _v)
                sub(/\*\*.*$/, "", _v)
                _v = norm(_v)
                # Compared by PREFIX: if an exotic separator survives the
                # trimming, "in progress · something" still counts as "in
                # progress". A silent bar is the worst way to be wrong, because
                # it reads as "there is no open work".
                if (_v ~ /^(in corso|in-corso|incorso|corso|in progress|in-progress|inprogress|aperto|aperta|open|active|attivo|attiva|ongoing|wip|running|live)([^a-z0-9-].*)?$/) open = 1
            }
        }

        # --- A PIECE -------------------------------------------------------
        /^##[^#]/ {
            endpiece()
            seenh = 1; inpiece = 1; h_d = 0; h_t = 0; r_d = 0; r_t = 0
            idx++
            _l = tolower($0)
            # The piece number, whatever it is called. tolower does not change
            # lengths, so the offsets stay valid.
            if (match(_l, /(pezzo|piece|parte|part|fase|phase|passo|step|blocco|block|sprint|milestone|tappa|stage)[ \t]+[0-9]+/)) {
                _t = substr(_l, RSTART, RLENGTH)
                if (match(_t, /[0-9]+/)) idx = substr(_t, RSTART, RLENGTH) + 0
            }
            # The counter, with or without the asterisks around it.
            if (match($0, /\([0-9]+[ \t]*\/[ \t]*[0-9]+\)/)) {
                _t = substr($0, RSTART + 1, RLENGTH - 2)
                split(_t, a, "/")
                h_d = a[1] + 0; h_t = a[2] + 0
            }
            next
        }

        # --- A task row, TABLE form ----------------------------------------
        inpiece && /^[ \t]*\|/ {
            n = split($0, f, "|")
            for (i = 1; i <= n; i++) {
                g = norm(f[i])
                if (isdone(g)) { r_t++; r_d++; break }
                if (isopen(g)) { r_t++; break }
            }
        }

        # --- A task row, TICK LIST form ------------------------------------
        # `- [x] thing` / `- [ ] thing`. It is how a plan gets written in English
        # nine times out of ten, and it used to count for nothing.
        inpiece && /^[ \t]*([-*+]|[0-9]+[.)])[ \t]*\[[^]]?\]/ {
            _b = $0
            sub(/^[ \t]*([-*+]|[0-9]+[.)])[ \t]*\[/, "", _b)
            _c = substr(_b, 1, 1)
            r_t++
            if (_c != "]" && _c != " " && _c != "\t") r_d++
        }

        END { newfile(); if (out != "") printf "%s\t%s\n", outfile, out }
    ' "${_plan_files[@]}" 2>/dev/null)

    # --- Filter 2: fading out on completion ---
    _plan_seg=""; _plan_file=""
    case "$_plan_raw" in
        *"$(printf '\t')"*)
            _plan_file=${_plan_raw%%$'\t'*}
            _plan_seg=${_plan_raw#*$'\t'}
            ;;
    esac
    if [ -n "$_plan_seg" ] && [ -n "$_plan_file" ]; then
        _fade_min=${CC_PLAN_DONE_FADE_MIN:-10}
        case "$_fade_min" in ''|*[!0-9]*) _fade_min=10 ;; esac
        # Local state, not published data - but it is still a path-derived file on
        # someone's disk, so it is created private and every write is wrapped in a
        # group whose stderr is closed BEFORE the redirection is attempted.
        _stamp_dir="$HOME/.claude/state/plan-fade"
        _pkey=${_plan_file//\//_}; _pkey=${_pkey//[^A-Za-z0-9._-]/_}
        _stamp="$_stamp_dir/$_pkey"
        case "$_plan_seg" in
            *"· completo")
                if [ "$_fade_min" -gt 0 ]; then
                    if [ ! -f "$_stamp" ]; then
                        mkdir -p "$_stamp_dir" 2>/dev/null
                        _mt=$(pk_mtime "$_plan_file")
                        case "$_mt" in ''|*[!0-9]*) _mt=$(date +%s) ;; esac
                        printf '%s\n' "$_mt" > "$_stamp" 2>/dev/null
                    fi
                    _t0=$(cat "$_stamp" 2>/dev/null)
                    case "$_t0" in ''|*[!0-9]*) _t0=$(date +%s) ;; esac
                    [ $(( $(date +%s) - _t0 )) -ge $(( _fade_min * 60 )) ] && _plan_seg=""
                fi
                ;;
            *)
                # A reopened task deletes the mark: the countdown starts from scratch at
                # the next completion, instead of staying expired forever.
                [ -f "$_stamp" ] && rm -f "$_stamp" 2>/dev/null
                ;;
        esac
    fi
    [ -n "$_plan_seg" ] && plan_info=" ${GRAY}⛭ ${_plan_seg}${RESET}"
fi

# --- Effort (the reasoning effort level, already read at the top) ---
effort_info=""
if ! pk_off effort && [ -n "$effort_level" ]; then
    effort_info=" ${GRAY}[${effort_level}]${RESET}"
fi

# --- Autonomous mode + presence (the block is explained at the top of the file) ---
# `session_id` from the JSON first; the transcript's basename is the same id (the binary
# names the transcript after it) and stays as the fallback for a JSON without the field.
# Colours: `auto` in cyan like every highlighted name here; `presente` green because with
# him at the keyboard the gates treat the session as attended, `assente` orange because
# that is the state the gates protect — the same orange as "changes" and "paused".
auto_info=""
if ! pk_off auto; then
    _au_sid=$session_id
    if [ -z "$_au_sid" ] && [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ]; then
        _au_sid=${transcript_path##*/}; _au_sid=${_au_sid%.jsonl}
    fi
    _au_label=$(pk_auto_label "$_au_sid")
    # `presente max` -> [auto: presente · max]; the level in the default colour, as Ema set it.
    _au_lv=""
    case "$_au_label" in *" "*) _au_lv=" ${GRAY}·${RESET} ${_au_label#* }" ;; esac
    case "$_au_label" in
        presente|"presente "*) auto_info=" ${GRAY}[${CYAN}auto${GRAY}: ${GREEN}${T_AUTO_PRESENT}${_au_lv}${GRAY}]${RESET}" ;;
        assente|"assente "*)   auto_info=" ${GRAY}[${CYAN}auto${GRAY}: ${ORANGE}${T_AUTO_ABSENT}${_au_lv}${GRAY}]${RESET}" ;;
    esac
fi

# --- The session cache: warm or cold ---
# With a warm cache a turn RE-READS the context at a fraction of the price; with a cold one it
# buys the whole thing again. It is there to decide whether to pick the work back up now or
# later, and it is a PER-SESSION number, like the context bar: every window runs its own status
# line and sees its own.
# The real work is done by ~/.claude/statusline-cache.py, which reads the TTL from the data
# instead of assuming it. Here a python3 is paid for only when the transcript has changed:
# between one turn and the next the expiry instant does not move, and the countdown is shell
# arithmetic.
cache_info=""
if ! pk_off cache && [ -n "$transcript_path" ] && [ "$transcript_path" != "null" ] && [ -f "$transcript_path" ] \
   && [ -f "$HOME/.claude/statusline-cache.py" ]; then
    _ch_sid=${transcript_path##*/}; _ch_sid=${_ch_sid%.jsonl}
    _ch_cache="${cache_dir}/cachettl-${_ch_sid}"
    # BSD and GNU stat do not share a syntax, and `stat -f` on GNU reports FILESYSTEM
    # data rather than a timestamp - so on Linux this quietly fed a mount path into
    # arithmetic instead of an epoch. Try one, fall back to the other.
    _ch_mtime=$(pk_mtime "$transcript_path")
    _ch_om=""; _ch_exp=""; _ch_ttl=""
    if [ -f "$_ch_cache" ]; then
        IFS=' ' read -r _ch_om _ch_exp _ch_ttl < "$_ch_cache" 2>/dev/null
        [ "$_ch_om" != "$_ch_mtime" ] && _ch_exp=""
    fi
    if [ -z "$_ch_exp" ]; then
        IFS=' ' read -r _ch_exp _ch_ttl <<EOF
$(python3 "$HOME/.claude/statusline-cache.py" "$transcript_path" 2>/dev/null)
EOF
        if [ -n "$_ch_exp" ] && [ -n "$_ch_mtime" ]; then
            mkdir -p "$cache_dir" 2>/dev/null
            printf '%s %s %s' "$_ch_mtime" "$_ch_exp" "$_ch_ttl" > "${_ch_cache}.$$" 2>/dev/null &&
                mv -f "${_ch_cache}.$$" "$_ch_cache" 2>/dev/null
        fi
    fi
    if [ -n "$_ch_exp" ] && [ "$_ch_exp" -gt 0 ] 2>/dev/null; then
        _ch_left=$(( _ch_exp - now ))
        if [ "$_ch_left" -gt 0 ]; then
            # Green while there is room, orange in the last quarter of an hour: that is
            # where "answer now or in ten minutes" starts to cost real money.
            if [ "$_ch_left" -le 900 ]; then _ch_col=$ORANGE; else _ch_col=$GIT_GREEN; fi
            # Two spaces between the dot and the time: pushed together they read as one thing.
            cache_info=" ${GRAY}${T_CACHE} ${_ch_col}⬤${GRAY}  $(fmt_hm "$_ch_left")${RESET}"
        else
            cache_info=" ${GRAY}${T_CACHE} ◌${RESET}"
        fi
    fi
fi

# --- Output ---
# Line 1: directory, git, context, cache, plan, model, effort
printf "%s%s%s%s%s %s%s%s\n" \
    "${dir_display}" \
    "${git_info}" \
    "${context_info}" \
    "${cache_info}" \
    "${plan_info}" \
    "${GRAY}[${model_label}]${RESET}" \
    "${effort_info}${auto_info}" \
    "${cost_info}"

# Line 2: the usage windows in detail (Claude.ai subscribers only)
if [ -n "$rate_info" ]; then
    printf "%s\n" "${rate_info}"
fi

# Line 3: the bmad-loop run, when there is one
if [ -n "$bmad_info" ]; then
    printf "%s\n" "${bmad_info}"
fi
exit 0
