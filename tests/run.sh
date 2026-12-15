#!/usr/bin/env bash
# —pacekeeper—> · the test suite
#
# WHY THIS FILE EXISTS. Six adversarial review passes read this program and missed five
# defects; every one of the five was found the moment somebody RAN it. Reading is not the
# filter. This is the filter, and it takes two seconds.
#
# WHAT IT REFUSES TO DO. It never touches a real $HOME. Every case runs against a
# throwaway home and a throwaway TMPDIR, because this program WRITES while it runs: a
# check that "only reads" once destroyed a real quota record on the author's machine.
#
# PROVE IT CAN FAIL. `./tests/run.sh --prove` re-introduces the repaired defects
# into a copy of the sources, one at a time, and asserts the suite goes RED for each. A
# suite that has never been seen to fail certifies nothing.

set -u

REPO="${PK_REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
SL="$REPO/statusline.sh"
INST="$REPO/install.sh"

PASS=0; FAIL=0; SKIP=0
FAILED_NAMES=""

ROOT=$(mktemp -d "${TMPDIR:-/tmp}/pacekeeper-tests.XXXXXX") || exit 1
case "$ROOT" in
    /tmp/*|/private/tmp/*|/var/folders/*|/private/var/folders/*) : ;;
    *) printf 'refusing to run: %s is not a temporary directory\n' "$ROOT" >&2; exit 1 ;;
esac
# Cleaned TWICE, with a pause between. The fetcher cases deliberately spawn a detached
# process, and it can still be writing into the throwaway home when the suite exits — the
# first `rm -rf` then reports "Directory not empty" and leaves litter behind in the real
# temp directory. Waiting once and sweeping again costs a fifth of a second.
trap 'rm -rf "$ROOT" 2>/dev/null; sleep 0.2; rm -rf "$ROOT" 2>/dev/null' EXIT

# ------------------------------------------------------------------- --prove
# A suite nobody has seen fail certifies nothing. This re-introduces the defects
# that were actually repaired, one at a time, into a COPY of the sources, and demands that
# the suite go red for each. If one of them comes back green, that case is decoration.
if [ "${1:-}" = "--prove" ]; then
    PROVEN=0; UNPROVEN=0
    prove_one() {
        local label="$1" file="$2" old="$3" new="$4" dir rc
        dir=$(mktemp -d "$ROOT/mutant.XXXXXX")
        # EVERY source the suite reads has to be copied, not just the ones being mutated.
        # `bmad-versions.sh` was missing and the cases that exercise it (F1, F2) then failed
        # in EVERY mutant — so every mutation reported "caught" while being caught by a
        # missing file rather than by the defect. A mutation caught for the wrong reason
        # certifies nothing, and it looks exactly like one caught for the right reason.
        cp "$REPO/statusline.sh" "$REPO/install.sh" "$REPO/pacekeeper-quota" \
           "$REPO/statusline-bmad.py" "$REPO/statusline-cache.py" "$REPO/bmad-versions.sh" \
           "$dir/" || return 1
        mkdir -p "$dir/tests" && cp "$REPO/README.md" "$dir/" 2>/dev/null
        if ! python3 - "$dir/$file" "$old" "$new" <<'PY'
import sys
path, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(path, encoding='utf-8').read()
n = s.count(old)
if n != 1:
    sys.exit("anchor found %d times, need exactly 1" % n)
open(path, 'w', encoding='utf-8').write(s.replace(old, new))
PY
        then
            printf '  BROKEN  %s (the mutation no longer applies to this source)\n' "$label"
            UNPROVEN=$((UNPROVEN + 1)); return
        fi
        PK_REPO="$dir" bash "$0" > "$dir/out.txt" 2>&1
        rc=$?
        if [ "$rc" -ne 0 ]; then
            printf '  caught  %s  (%s)\n' "$label" "$(tail -1 "$dir/out.txt" | head -c 60)"
            PROVEN=$((PROVEN + 1))
        else
            printf '  MISSED  %s  - the suite stayed green with this defect back in\n' "$label"
            UNPROVEN=$((UNPROVEN + 1))
        fi
    }

    printf 'Putting the repaired defects back, one at a time:\n\n'

    prove_one "the renewal countdown prints nothing" statusline.sh \
        "    print((target - today).days, int(until.timestamp()), hhmm.strftime('%H:%M') if hhmm else '-')" \
        "    pass"

    prove_one "no grammar check before the arithmetic" statusline.sh \
        "        [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) ;;" \
        "        *:*) ;;"

    prove_one "a disabled cache dot is drawn anyway" statusline.sh \
        "if ! pk_off cache && [ -n" \
        "if [ -n"

    prove_one "a re-run forgets the components switched off" install.sh \
        "DISABLE=\$(conf_value DISABLE | tr -d '[:space:]')
# OFF BY DEFAULT" \
        "DISABLE=\"\"
# OFF BY DEFAULT"

    prove_one "a re-run turns publishing off" install.sh \
        "if [ \"\$(conf_value PUBLISH_STATE)\" = yes ]; then" \
        "if false; then"

    prove_one "the piped install loses the executable bit of the fetcher" install.sh \
        "\"\$CLAUDE_DIR/pacekeeper-quota\" \"\$CLAUDE_DIR/bmad-versions.sh\"" \
        "\"\$CLAUDE_DIR/pacekeeper-quota\""

    prove_one "an unpriced model no longer abandons the sum" statusline.sh \
        "                    unknown = True" \
        "                    unknown = False"

    prove_one "two installs in one second share a manifest" install.sh \
        "while [ -e \"\$MANIFEST_DIR/\$STAMP.manifest\" ]; do" \
        "while false; do"

    prove_one "a leading zero reaches the shell arithmetic again" statusline.sh \
        "    case \"\$1\" in 0[0-9]*) return 1 ;; esac" \
        "    case \"\$1\" in 0[0-9][0-9][0-9]zz*) return 1 ;; esac"

    prove_one "publishing off no longer stops the shared file" statusline.sh \
        "    if [ \"\$has_wreset\" = true ] && [ \"\$PK_PUBLISH\" != no ] \\" \
        "    if [ \"\$has_wreset\" = true ] \\"

    prove_one "the restart is judged only against the published file" statusline.sh \
        "        elif [ -n \"\$_qo_seen\" ]; then" \
        "        elif [ -n \"\" ]; then"

    prove_one "the bmad run goes back onto line 2" statusline.sh \
        "elif [ -n \"\$bmad_block\" ]; then
    bmad_info=\"  \${bmad_block}\${RESET}\"" \
        "elif [ -n \"\$bmad_block\" ]; then
    rate_info=\"\${rate_info}\${sep}\${bmad_block}\${RESET}\""

    prove_one "a machine with no bmad is worked for anyway" statusline.sh \
        "if [ -n \"\$_bv_loop_have\" ] || [ -n \"\$_bv_man\" ] || command -v bmad-loop >/dev/null 2>&1; then" \
        "if true; then"

    prove_one "an idle session goes back to its own stale reading" statusline.sh \
        "            elif awk -v a=\"\$five_pct\" -v b=\"\$_sh_p\" 'BEGIN{ exit !(b > a) }'; then" \
        "            elif false; then"

    prove_one "an idle session with a touched transcript lowers the shared figure again" statusline.sh \
        "           && [ \"\$_wp_int\" -lt \"\$_rl_o7p\" ] 2>/dev/null; then
            _rl_write=no; _rl_fresh=no" \
        "           && false; then
            _rl_write=no; _rl_fresh=no"

    prove_one "a timestamp inside a tool result dates the entry again" statusline.sh \
        "jq -Rr 'fromjson? | objects | .timestamp | strings'" \
        "jq -Rr 'fromjson? | objects | (.. | .timestamp? // empty) | strings'"

    prove_one "an expired five-hour deadline makes a yardstick again" statusline.sh \
        "[ \"\$_rl_o5\" -gt \"\$_qo_shst\" ] 2>/dev/null; then _qo_sh5live=yes; fi" \
        "true; then _qo_sh5live=yes; fi"

    prove_one "a touched transcript dates an idle session again" statusline.sh \
        "                    _rl_tage=\$(( _rl_now - _rl_lep ))" \
        "                    _rl_tage=0"

    prove_one "a shared reading with no five-hour window is the yardstick again" statusline.sh \
        "[ \"\$_rl_o7r\" = \"\$week_reset\" ] && [ \"\$_qo_sh5live\" = yes ] \\" \
        "[ \"\$_rl_o7r\" = \"\$week_reset\" ] \\"

    prove_one "a reading with no five-hour window moves the week again" statusline.sh \
        "       && { [ \"\$five_reset\" -gt \"\$_rl_now\" ] 2>/dev/null || { [ \"\$_rl_nowin\" != no ] && [ \"\$_qo_rok\" = yes ]; }; } \\
       && [ -n \"\$week_reset\" ]" \
        "       && [ -n \"\$week_reset\" ]"

    prove_one "the shared number is allowed to bounce again" statusline.sh \
        "                 && awk -v a=\"\$five_pct\" -v b=\"\$_rl_o5p\" 'BEGIN{ exit !(a < b) }' 2>/dev/null; then" \
        "                 && false; then"

    prove_one "the update notice stops being conditional" statusline.sh \
        "    if pk_newer \"\$_bv_loop_have\" \"\$_bv_loop_latest\"; then" \
        "    if true; then"

    prove_one "the channel is guessed from a hyphen again" statusline.sh \
        "                pk_newer \"\$_bv_m_have\" \"\$_bv_m_latest\" && _bv_m_want=\$_bv_m_latest" \
        "                :"

    prove_one "a prerelease outranks its own final release again" statusline.sh \
        "            if (ap != \"\" && bp == \"\") exit 0      # 6.0.0-Beta.8 -> 6.0.0 : newer" \
        "            if (ap != \"\" && bp == \"\") exit 1"

    prove_one "the module version is read instead of the installation one" statusline.sh \
        "        _bv_m_have=\$(awk '/^installation:/{f=1; next} f && /^[[:space:]]+version:/{gsub(/[[:space:]\"]/,\"\",\$2); print \$2; exit} f && /^[^[:space:]]/{exit}' \"\$_bv_man\" 2>/dev/null)" \
        "        _bv_m_have=\$(awk '/^[[:space:]]+version:/{gsub(/[[:space:]\"]/,\"\",\$2); v=\$2} END{print v}' \"\$_bv_man\" 2>/dev/null)"

    prove_one "an exceeded limit is thrown away again" statusline.sh \
        "    [ \"\${1%%.*}\" -le 1000 ] 2>/dev/null || return 1" \
        "    [ \"\${1%%.*}\" -le 100 ] 2>/dev/null || return 1"

    prove_one "the countdown depends on the percentage again" statusline.sh \
        "if [ -n \"\$five_reset\" ] && [ \"\$five_reset\" != \"null\" ]; then
    if [ -n \"\$five_block\" ]; then" \
        "if [ -n \"\$five_reset\" ] && [ \"\$five_reset\" != \"null\" ] && [ -n \"\$five_pct\" ]; then
    if [ -n \"\$five_block\" ]; then"

    prove_one "line two stops folding and is cut off again" statusline.sh \
        "    [ -n \"\$c\" ] && [ \"\$c\" -ge 20 ] 2>/dev/null || c=\"\"" \
        "    c=\"\""

    prove_one "the pace bands all collapse into one colour" statusline.sh \
        "    printf \"%d %s\", x, (x > 2700 ? \"R\" : (x > 900 ? \"A\" : (x >= -2700 ? \"G\" : \"Y\")))" \
        "    printf \"%d %s\", x, \"G\""

    prove_one "the pace is measured against the wrong window" statusline.sh \
        "    win = 18000" \
        "    win = 25200"

    prove_one "the run's start time is read as UTC again" statusline-bmad.py \
        "            stamp = stamp.astimezone()" \
        "            stamp = stamp.replace(tzinfo=datetime.timezone.utc)"

    prove_one "an unknown age is drawn as 0m again" statusline.sh \
        "                [ -n \"\$_bm_elapsed\" ] && _bm_body=\"\${_bm_body} \$(fmt_hm \"\$_bm_elapsed\")\"" \
        "                _bm_body=\"\${_bm_body} \$(fmt_hm \"\${_bm_elapsed:-0}\")\""

    prove_one "an upgrade no longer moves the billing anniversary" statusline.sh \
        "            if [ \"\$_ps_kind\" = upgrade ] && [ -n \"\$_ps_day\" ] && [ -n \"\$_ps_hhmm\" ] \\" \
        "            if [ \"\$_ps_kind\" = never ] && [ -n \"\$_ps_day\" ] && [ -n \"\$_ps_hhmm\" ] \\"

    prove_one "a downgrade moves the anniversary too" statusline.sh \
        "                if [ \"\$_ps_to\" -gt \"\$_ps_from\" ]; then _ps_kind=\"upgrade\"; else _ps_kind=\"downgrade\"; fi" \
        "                _ps_kind=\"upgrade\""

    prove_one "the yardstick is a seventh whatever the window" statusline.sh \
        "    shtxt = sprintf(\"%.1f\", share); sub(/\\./, dsep, shtxt);" \
        "    shtxt = sprintf(\"%.1f\", 100 / 7); sub(/\\./, dsep, shtxt);"

    prove_one "the yardstick is never dropped on a narrow terminal" statusline.sh \
        "    week_block=\"\$week_block_noshare\"" \
        "    :"

    prove_one "the day counter is a prefix in every language" statusline.sh \
        "        _didx=\$(printf \"\$T_DAY_IDX\" \"\$day_idx\")" \
        "        _didx=\"\${T_DAY}\${day_idx}\""

    prove_one "a wide glyph is one column again" statusline.sh \
        "    printf '%s' \"\$(( \${#_s} + \${#_wide} ))\"" \
        "    printf '%s' \"\${#_s}\""

    prove_one "a snap-back inside the hour is an upgrade again" statusline.sh \
        "                [ \"\$_ps_back\" = \"\$tier_label -> \$_ps_prev\" ] && _ps_kind=\"bounce\"" \
        "                :"

    prove_one "one cache for every home under the same TMPDIR" statusline.sh \
        "cache_dir=\"\${TMPDIR:-/tmp}/cc-statusline-cache-\$(id -u 2>/dev/null || echo 0)-\$(printf '%s' \"\$HOME\" | cksum | cut -d' ' -f1)\"" \
        "cache_dir=\"\${TMPDIR:-/tmp}/cc-statusline-cache-\$(id -u 2>/dev/null || echo 0)\""

    prove_one "every locale but Italian falls back to English" statusline.sh \
        "    ja|ja_*|ja.*)       UI_LANG=ja ;;" \
        "    ja|ja_*|ja.*)       UI_LANG=en ;;"

    prove_one "an announced restart is ignored" statusline.sh \
        "    if [ \"\$has_wreset\" = true ] && [ -n \"\$PK_RESET_AT\" ]; then" \
        "    if false; then"

    prove_one "an announced restart is never dated at its instant" statusline.sh \
        "            _qo_origin=\$_qo_ra" \
        "            :"

    prove_one "LC_ALL=C hides the language in LANG again" statusline.sh \
        "        case \"\$_pk_l\" in \"\"|C|C.*|POSIX) continue ;; esac" \
        "        case \"\$_pk_l\" in \"\") continue ;; esac"

    prove_one "the hand-over card cannot tell its age" statusline-bmad.py \
        "    now_s = now.timestamp() if hasattr(now, \"timestamp\") else float(now)" \
        "    now_s = now"

    prove_one "a run taken in hand reads as paused again" statusline-bmad.py \
        "            status = \"manual\"" \
        "            pass"

    prove_one "a new reading no longer reaches the readings log" statusline.sh \
        "        _rl_pk seven_day_used_pct;  [ \"\$_rl_pv\" = \"\$week_pct\" ]   || _rl_journal=yes" \
        "        _rl_pk seven_day_used_pct;  [ \"\$_rl_pv\" = \"\$week_pct\" ]   || :"

    prove_one "the readings log grows without a limit again" statusline.sh \
        "&& mv -f \"\$_qr_log\" \"\$_qr_log.1\" 2>/dev/null" \
        "&& :"

    prove_one "the readings log copies instead of rotating" statusline.sh \
        "&& mv -f \"\$_qr_log\" \"\$_qr_log.1\" 2>/dev/null" \
        "&& cp \"\$_qr_log\" \"\$_qr_log.1\" 2>/dev/null"

    prove_one "the readings log writes the adopted five-hour figure" statusline.sh \
        "\"\${_qr_five:--}\"" \
        "\"\${five_pct:--}\""

    prove_one "a lock held by another session no longer stops the rotation" statusline.sh \
        "        if [ \"\$_qr_held\" = yes ]; then" \
        "        if true; then"

    prove_one "the width is counted in bytes again under LC_ALL=C" statusline.sh \
        "    [ -n \"\$PK_WIDTH_LOC\" ] && { local LC_ALL=\$PK_WIDTH_LOC; } 2>/dev/null" \
        "    :"

    prove_one "the context bar ignores the size of the window again" statusline.sh \
        "    if [ -n \"\$ctx_tokens\" ]; then" \
        "    if false; then"

    prove_one "the context bar goes back to the thresholds of the 1M scale" statusline.sh \
        "    elif [ \"\$ctx_pct\" -ge 85 ]; then
        ctx_color=\"\$RED\"
    elif [ \"\$ctx_pct\" -ge 70 ]; then" \
        "    elif [ \"\$ctx_pct\" -ge 58 ]; then
        ctx_color=\"\$RED\"
    elif [ \"\$ctx_pct\" -ge 38 ]; then"

    prove_one "the compaction override is ignored again" statusline.sh \
        "            [ \"\$_cx_alt\" -lt \"\$_cx_point\" ] && _cx_point=\$_cx_alt" \
        "            :"

    prove_one "a smaller output buffer is ignored again" statusline.sh \
        "            _cx_out=\$_cx_v" \
        "            :"

    prove_one "the window is estimated from the rounded percentage again, so red comes late" statusline.sh \
        "        _cx_win=\$(( ctx_tokens * 200 / (2 * ctx_pct + 1) ))" \
        "        _cx_win=\$(( ctx_tokens * 100 / ctx_pct ))"

    prove_one "the release count stops including the target itself" statusline.sh \
        "                if (cmp(v[i], a) > 0 && cmp(v[i], b) <= 0) c++" \
        "                if (cmp(v[i], a) > 0 && cmp(v[i], b) < 0) c++"

    prove_one "the installed version reaches the terminal unfiltered" statusline.sh \
        "            ''|*[!0-9A-Za-z._-]*) printf '%s (%s)' \"\$1\" \"\$3\"; return 0 ;;" \
        "            '') printf '%s (%s)' \"\$1\" \"\$3\"; return 0 ;;"

    prove_one "a failed fetch loses the newest cached release again" bmad-versions.sh \
        "method_releases=\$(printf '%s\\n' \"\$_p_m_rel\"" \
        "method_releases=\$(printf '%s' \"\$_p_m_rel\""

    prove_one "junk in the cached release list is counted again" statusline.sh \
        "                if (v[i] !~ /^[vV]?[0-9]+(\\.[0-9]+)*\$/ || seen[v[i]]++) continue" \
        "                if (v[i] == \"\" || seen[v[i]]++) continue"

    prove_one "the update notice ignores the width of the terminal again" statusline.sh \
        "    [ \"\$(pk_visible \"\$bmad_info\")\" -le \"\$_cols\" ] 2>/dev/null && break" \
        "    break"

    prove_one "a leading plus sign in the compaction override is refused again" statusline.sh \
        "        _cx_v=\${_cx_v#+}" \
        "        :"

    printf '\n%d of %d mutations were caught\n' "$PROVEN" "$((PROVEN + UNPROVEN))"
    [ "$UNPROVEN" -eq 0 ] || exit 1
    exit 0
fi

# ----------------------------------------------------------------- reporting
ok()   { PASS=$((PASS + 1)); }
bad()  {
    FAIL=$((FAIL + 1)); FAILED_NAMES="$FAILED_NAMES
  - $1"
    printf '  FAIL  %s\n        wanted: %s\n        got:    %s\n' "$1" "$2" "$3"
}
skip() { SKIP=$((SKIP + 1)); printf '  SKIP  %s (%s)\n' "$1" "$2"; }

has()     { case "$3" in *"$2"*) ok ;; *) bad "$1" "contains [$2]" "$3" ;; esac; }
hasnt()   { case "$3" in *"$2"*) bad "$1" "does NOT contain [$2]" "$3" ;; *) ok ;; esac; }
matches() { if printf '%s' "$3" | grep -Eq "$2"; then ok; else bad "$1" "matches /$2/" "$3"; fi; }
equals()  { [ "$2" = "$3" ] && ok || bad "$1" "[$2]" "[$3]"; }

# ----------------------------------------------------------------- fixtures
py() { python3 -c "$1"; }

TODAY_DOM=$(py "import datetime;print(datetime.date.today().day)")
TOMORROW_DOM=$(py "import datetime;print((datetime.date.today()+datetime.timedelta(days=1)).day)")
IN45=$(py "import datetime;print(datetime.date.today()+datetime.timedelta(days=45))")
# A time later TODAY, when there is enough of the day left for one to exist.
SOON=$(py "
import datetime
t = datetime.datetime.now() + datetime.timedelta(minutes=70)
print(t.strftime('%H:%M') if t.date() == datetime.date.today() else '')
")

new_home() {
    local h
    h=$(mktemp -d "$ROOT/home.XXXXXX")
    mkdir -p "$h/.claude" "$h/tmp"
    printf '{\n  "organizationRateLimitTier": "max_5x"\n}\n' > "$h/.claude.json"
    printf '%s' "$h"
}

conf() { printf '%s\n' "$2" > "$1/.claude/subscription.conf"; }
# Where the script keeps its caches for a throwaway home: TMPDIR is "$h/tmp/" and the key
# carries the user id AND a checksum of $HOME, which is what keeps two homes apart.
cache_dir_of() { printf '%s/tmp/cc-statusline-cache-%s-%s' "$1" "$(id -u)" "$(printf '%s' "$1" | cksum | cut -d' ' -f1)"; }

# A status-line payload. $1/$2 are the two percentages, $3/$4 the two reset stamps,
# $5 a transcript path. Empty $1 means: no rate_limits at all, i.e. an API key.
payload() {
    local now; now=$(date +%s)
    if [ -z "$1" ]; then
        printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","context_window":{"used_percentage":12}}' "${5:-}"
    else
        printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","context_window":{"used_percentage":12},"rate_limits":{"five_hour":{"used_percentage":%s,"resets_at":%s},"seven_day":{"used_percentage":%s,"resets_at":%s}},"effort":{"level":"high"}}' \
            "${5:-}" "$1" "${3:-$((now + 7000))}" "$2" "${4:-$((now + 300000))}"
    fi
}

# Same as render(), in the language asked for. An empty language means "do not override":
# the script is left to read the locale, which is how a real installation gets its labels.
render_lang() {
    local lang="$1" home="$2" json="$3"
    printf '%s' "$json" > "$home/in.json"
    if [ -n "$lang" ]; then
        OUT=$(HOME="$home" TMPDIR="$home/tmp/" CC_STATUSLINE_LANG="$lang" COLUMNS="${COLUMNS:-}" \
                bash "$SL" < "$home/in.json" 2>"$home/stderr.txt")
    else
        OUT=$(env -u CC_STATUSLINE_LANG HOME="$home" TMPDIR="$home/tmp/" COLUMNS="${COLUMNS:-}" \
                bash "$SL" < "$home/in.json" 2>"$home/stderr.txt")
    fi
    OUT=$(printf '%s' "$OUT" | LC_ALL=C sed 's/\x1b\[[0-9;]*m//g')
    L1=$(printf '%s' "$OUT" | sed -n '1p')
    L2=$(printf '%s' "$OUT" | sed -n '2p')
    L3=$(printf '%s' "$OUT" | sed -n '3p')
    NLINES=$(printf '%s\n' "$OUT" | grep -c '')
    ERR=$(cat "$home/stderr.txt")
}

# Runs the status line and leaves the result in OUT / L1 / L2 / ERR.
# Same as render(), with a terminal width declared. pk_cols reads $COLUMNS first, so this
# is the honest way to ask "what would this look like in a window that narrow".
render_at() {
    local cols="$1"; shift
    COLUMNS="$cols" render "$@"
}

render() {
    local home="$1" json="$2"
    printf '%s' "$json" > "$home/in.json"
    OUT=$(HOME="$home" TMPDIR="$home/tmp/" CC_STATUSLINE_LANG=en COLUMNS="${COLUMNS:-}" \
            bash "$SL" < "$home/in.json" 2>"$home/stderr.txt")
    OUT=$(printf '%s' "$OUT" | LC_ALL=C sed 's/\x1b\[[0-9;]*m//g')
    L1=$(printf '%s' "$OUT" | sed -n '1p')
    L2=$(printf '%s' "$OUT" | sed -n '2p')
    NLINES=$(printf '%s\n' "$OUT" | grep -c '')
    L3=$(printf '%s' "$OUT" | sed -n '3p')
    NLINES=$(printf '%s' "$OUT" | grep -c '')
    ERR=$(cat "$home/stderr.txt")
}

# Every rendering must be silent on stderr. A status line that writes to stderr writes
# onto the user's terminal, which is how a malformed RENEWAL_TIME announced itself.
quiet() { equals "$1: nothing on stderr" "" "$ERR"; }

# ================================================================= 1. renewal
section() { printf '\n%s\n' "$1"; }

section "The renewal countdown"

h=$(new_home); render "$h" "$(payload 22.5 41.2)"
hasnt "R1  no config file: the charge is not mentioned" "Max 5x (" "$L2"
has   "R1b no config file: the plan still is"           "Max 5x" "$L2"
hasnt "R1c and it is not preceded by a plan word"     "plan Max" "$L2"

h=$(new_home); conf "$h" "RENEWAL_DAY=$TODAY_DOM"; render "$h" "$(payload 22.5 41.2)"
has   "R2  renewal today, no time declared" "Max 5x (today)" "$L2"; quiet "R2"

h=$(new_home); conf "$h" "RENEWAL_DAY=$TOMORROW_DOM"; render "$h" "$(payload 22.5 41.2)"
has   "R3  renewal tomorrow" "Max 5x (tomorrow)" "$L2"; quiet "R3"

if [ -n "$SOON" ]; then
    h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=%s\n' "$TODAY_DOM" "$SOON")"
    render "$h" "$(payload 22.5 41.2)"
    matches "R4  today, charge still ahead: an hours countdown" "Max 5x \\(-[0-9]+[hm]" "$L2"
    quiet "R4"
else
    skip "R4  today, charge still ahead" "less than 70 minutes of today left"
fi

h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=00:00\n' "$TODAY_DOM")"
render "$h" "$(payload 22.5 41.2)"
matches "R5  today but already charged: rolls to the next one" "Max 5x \\(-[0-9]+d\\)" "$L2"

h=$(new_home); conf "$h" "RENEWAL=$IN45"; render "$h" "$(payload 22.5 41.2)"
has   "R6  a fixed date 45 days out" "Max 5x (-45d)" "$L2"

h=$(new_home); conf "$h" "$(printf 'RENEWAL=2020-01-01\nPERIOD=yearly\n')"
render "$h" "$(payload 22.5 41.2)"
matches "R7  a past yearly date recurs" "Max 5x \\(-[0-9]+d\\)" "$L2"

h=$(new_home); conf "$h" "RENEWAL=2020-01-01"; render "$h" "$(payload 22.5 41.2)"
hasnt "R8  a past one-off date is not drawn" "Max 5x (" "$L2"

h=$(new_home); conf "$h" "RENEWAL_DAY=31"; render "$h" "$(payload 22.5 41.2)"
matches "R9  day 31 in a month that has 30" "Max 5x \\((today|tomorrow|-[0-9]+[dhm])" "$L2"

h=$(new_home); conf "$h" "RENEWAL_DAY=abc"; render "$h" "$(payload 22.5 41.2)"
hasnt "R10 a nonsense day draws no charge" "Max 5x (" "$L2"
has   "R10b and does not take the plan down with it" "Max 5x" "$L2"; quiet "R10"

h=$(new_home); conf "$h" "RENEWAL_TIME=15:41"; render "$h" "$(payload 22.5 41.2)"
hasnt "R11 a time with no date draws no charge" "Max 5x (" "$L2"; quiet "R11"

h=$(new_home); : > "$h/.claude/subscription.conf"; render "$h" "$(payload 22.5 41.2)"
has   "R12 an empty config still shows the plan" "Max 5x" "$L2"; quiet "R12"
# With no plan name the bracket would hang on nothing, so the charge keeps its label.
h=$(new_home); rm -f "$h/.claude.json"; conf "$h" "RENEWAL_DAY=3"; render "$h" "$(payload 22.5 41.2)"
matches "R13 no plan known: the charge keeps its words" "billed (today|tomorrow|in [0-9]+[dhm])" "$L2"; quiet "R13"

# ======================================================== 1b. a plan that changes
section "A plan that changes: logged always, the anniversary moved only on an upgrade"

# The account profile, rewritten as Claude Code would rewrite it. The mtime is pushed a few
# seconds ahead on purpose: the plan cache is broken by `-nt`, whose resolution is one
# second, and a rewrite inside the same second as the previous render would be invisible.
set_plan() {
    printf '{\n  "organizationRateLimitTier": "%s"\n}\n' "$2" > "$1/.claude.json"
    python3 - "$1/.claude.json" <<'PY'
import os, sys, time
t = time.time() + 5
os.utime(sys.argv[1], (t, t))
PY
}
plan_log()  { cat "$1/.claude/plan-changes.log" 2>/dev/null; }
plan_conf() { cat "$1/.claude/subscription.conf" 2>/dev/null; }
NOW_HHMM=$(date '+%H:%M')

# P1: the first sighting is remembered and is not a change.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\nPUBLISH_STATE=yes\n')"
render "$h" "$(payload 22.5 41.2)"
has    "P1  first sighting goes into plan-seen"        "Max 5x" "$(cat "$h/.claude/plan-seen")"
equals "P1b first sighting is not logged as a change" ""       "$(plan_log "$h")"
has    "P1c first sighting leaves the renewal alone"  "RENEWAL_DAY=3" "$(plan_conf "$h")"

# P2: the same plan again is silence.
render "$h" "$(payload 22.5 41.2)"
equals "P2  same plan, nothing logged" "" "$(plan_log "$h")"; quiet "P2"

# P3: an upgrade restarts the cycle: day and time move to now, the rest of the file survives.
set_plan "$h" default_claude_max_20x
render "$h" "$(payload 22.5 41.2)"; quiet "P3"
has     "P3  the upgrade is logged"                  "upgrade Max 5x -> Max 20x" "$(plan_log "$h")"
has     "P3b RENEWAL_DAY moved to today"             "RENEWAL_DAY=$TODAY_DOM"   "$(plan_conf "$h")"
matches "P3c RENEWAL_TIME moved to now"              "RENEWAL_TIME=$NOW_HHMM|RENEWAL_TIME=$(date '+%H:%M')" "$(plan_conf "$h")"
hasnt   "P3d the old day is gone"                    "RENEWAL_DAY=3"            "$(plan_conf "$h")"
has     "P3e the other lines survive"                "PUBLISH_STATE=yes"        "$(plan_conf "$h")"
has     "P3f the note says where the exact minute is" "receipt"                 "$(plan_conf "$h")"
equals  "P3g exactly one RENEWAL_DAY line"           "1" "$(grep -c '^RENEWAL_DAY=' "$h/.claude/subscription.conf")"
has     "P3h plan-seen now says the new plan"        "Max 20x" "$(cat "$h/.claude/plan-seen")"
render "$h" "$(payload 22.5 41.2)"
matches "P3i the countdown follows on the next redraw" "Max 20x \\(-(2[89]|3[01])d\\)" "$L2"
equals  "P3j the change is noticed once"             "1" "$(grep -c upgrade "$h/.claude/plan-changes.log")"

# P4: a downgrade is logged and moves nothing - it takes effect at the old anniversary.
set_plan "$h" default_claude_max_5x
render "$h" "$(payload 22.5 41.2)"; quiet "P4"
has   "P4  the downgrade is logged"          "downgrade Max 20x -> Max 5x" "$(plan_log "$h")"
has   "P4b the anniversary is kept"          "RENEWAL_DAY=$TODAY_DOM"      "$(plan_conf "$h")"
has   "P4c and the log says so"              "anniversary kept"            "$(plan_log "$h")"

# P5: two upgrades leave ONE note, not a pile. The log is aged two hours first: an upgrade
# right after a downgrade is a bounce (P11), and a bounce would not write a note at all.
touch -t "$(date -v-2H '+%Y%m%d%H%M' 2>/dev/null || date -d '-2 hours' '+%Y%m%d%H%M')" "$h/.claude/plan-changes.log"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
equals "P5  a second upgrade replaces the note" "1" "$(grep -c '^# pacekeeper: ' "$h/.claude/subscription.conf")"
equals "P5b and still one RENEWAL_TIME line"   "1" "$(grep -c '^RENEWAL_TIME=' "$h/.claude/subscription.conf")"
equals "P5c and it was a real upgrade, not a bounce" "2" "$(grep -c ' upgrade ' "$h/.claude/plan-changes.log")"

# P11: A -> B -> A INSIDE AN HOUR IS A BOUNCE. Measured 2026-09-15 and -17 on a live machine:
# 51 phantom changes in two days, every one an upgrade "back" to the real plan minutes after a
# phantom downgrade, and each rewrote RENEWAL_DAY to that day. The snap-back is logged as a
# bounce and moves nothing.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\n')"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"      # first sighting: 20x
set_plan "$h" default_claude_max_5x;  render "$h" "$(payload 22.5 41.2)"      # phantom downgrade
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"      # snap back
quiet "P11"
has    "P11  the snap-back is logged as a bounce"  "bounce Max 5x -> Max 20x" "$(plan_log "$h")"
hasnt  "P11b and not as an upgrade"                " upgrade "                "$(plan_log "$h")"
has    "P11c the anniversary is kept"              "RENEWAL_DAY=3"            "$(plan_conf "$h")"
has    "P11d and the time too"                     "RENEWAL_TIME=15:41"       "$(plan_conf "$h")"

# P12: TWO HOMES, ONE TMPDIR, TWO CACHES. This is how the phantom changes were born: a
# throwaway home (a test, the installer's preview) drawn with the machine's TMPDIR wrote its
# plan into the cache the real home was reading. The cache key carries the HOME now.
# h1's profile is dated two minutes back on purpose: the real profile is older than the cache
# the stranger writes, and that is what makes the stranger's cache win over it.
h1=$(new_home); conf "$h1" "RENEWAL_DAY=3"
printf '{\n  "organizationRateLimitTier": "default_claude_max_20x"\n}\n' > "$h1/.claude.json"
touch -t "$(date -v-2M '+%Y%m%d%H%M' 2>/dev/null || date -d '-2 minutes' '+%Y%m%d%H%M')" "$h1/.claude.json"
render "$h1" "$(payload 22.5 41.2)"                                            # h1 sees 20x
h2=$(new_home); conf "$h2" "RENEWAL_DAY=3"; set_plan "$h2" default_claude_max_5x  # h2 says 5x, freshly
printf '%s' "$(payload 22.5 41.2)" > "$h2/in.json"
HOME="$h2" TMPDIR="$h1/tmp/" CC_STATUSLINE_LANG=en bash "$SL" < "$h2/in.json" >/dev/null 2>&1
render "$h1" "$(payload 22.5 41.2)"                                            # h1 again
equals "P12  a stranger in the same TMPDIR changes nothing" "" "$(plan_log "$h1")"
has    "P12b h1 still knows its own plan"                   "Max 20x" "$(cat "$h1/.claude/plan-seen")"
has    "P12c and h2 saw its own, not h1's"                  "Max 5x"  "$(cat "$h2/.claude/plan-seen")"

# P6: a TIER= override is a statement, not an observation: nothing is compared.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nTIER=Max 5x\n')"
render "$h" "$(payload 22.5 41.2)"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
equals "P6  an override silences the detector" "" "$(plan_log "$h")"
has    "P6b and the day stays"                 "RENEWAL_DAY=3" "$(plan_conf "$h")"

# P7: a fixed RENEWAL= date is a yearly plan; the upgrade is logged, the file is not touched.
h=$(new_home); conf "$h" "RENEWAL=$IN45"
render "$h" "$(payload 22.5 41.2)"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
has    "P7  the upgrade is logged"          "upgrade"        "$(plan_log "$h")"
hasnt  "P7b RENEWAL_DAY is not invented"    "RENEWAL_DAY"    "$(plan_conf "$h")"
has    "P7c the fixed date stays"           "RENEWAL=$IN45"  "$(plan_conf "$h")"

# P8: no config file at all: an upgrade creates one with the two lines.
h=$(new_home); render "$h" "$(payload 22.5 41.2)"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"; quiet "P8"
has "P8  a config is born with the day"  "RENEWAL_DAY=$TODAY_DOM" "$(plan_conf "$h")"
has "P8b and the time"                   "RENEWAL_TIME="          "$(plan_conf "$h")"

# P9: a move with no rank on one side (Team) is a "change": logged, nothing moved.
h=$(new_home); set_plan "$h" default_claude_team; conf "$h" "RENEWAL_DAY=3"
render "$h" "$(payload 22.5 41.2)"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
has "P9  an unranked move is logged as a change" "change Team -> Max 20x" "$(plan_log "$h")"
has "P9b and moves nothing"                      "RENEWAL_DAY=3"          "$(plan_conf "$h")"

# P10: a stale lock from a dead redraw does not silence the detector forever.
h=$(new_home); conf "$h" "RENEWAL_DAY=3"; render "$h" "$(payload 22.5 41.2)"
mkdir -p "$h/.claude/.plan-seen.lock"; touch -t 200001010000 "$h/.claude/.plan-seen.lock"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
has "P10 a lock older than a minute is taken over" "upgrade" "$(plan_log "$h")"
h=$(new_home); conf "$h" "RENEWAL_DAY=3"; render "$h" "$(payload 22.5 41.2)"
mkdir -p "$h/.claude/.plan-seen.lock"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
equals "P10b a live lock means somebody else has it" "" "$(plan_log "$h")"


# ULTRA IS READ BY NAME. Measured 2026-12-14 after Max 5x -> Ultra: the rate tier went to
# default_claude_max_20x and the plan was drawn as "Max 20x"; after a /login the profile also
# carried planDisplayName "Ultra". Only that one word is read; anything else leaves the tier
# in charge.
set_profile() {
    printf '{\n  "organizationRateLimitTier": "%s",\n  "planDisplayName": "%s"\n}\n' "$2" "$3" > "$1/.claude.json"
    python3 - "$1/.claude.json" <<'PY'
import os, sys, time
t = time.time() + 5
os.utime(sys.argv[1], (t, t))
PY
}

# PU1: an Ultra profile is drawn as Ultra, and plan-seen says so.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\n')"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"; quiet "PU1"
matches "PU1  planDisplayName Ultra is drawn as Ultra" "Ultra \\(" "$L2"
hasnt   "PU1b and not as the tier it shares"           "Max 20x"  "$L2"
has     "PU1c plan-seen says Ultra"                    "Ultra"    "$(cat "$h/.claude/plan-seen")"

# PU2: Max 5x -> Ultra is an upgrade: logged, the anniversary moves (same as Max 5x -> 20x).
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\n')"
set_plan "$h" default_claude_max_5x; render "$h" "$(payload 22.5 41.2)"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"; quiet "PU2"
has   "PU2  Max 5x -> Ultra is an upgrade"  "upgrade Max 5x -> Ultra" "$(plan_log "$h")"
has   "PU2b the anniversary moves to today" "RENEWAL_DAY=$TODAY_DOM"  "$(plan_conf "$h")"

# PU3: the account was Ultra already and an older version wrote "Max 20x" into plan-seen
# (no marker): the first Max 20x -> Ultra is a relabel and moves nothing.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=14\nRENEWAL_TIME=04:28\n')"
printf '%s Max 20x\n' "$(( $(date +%s) - 600 ))" > "$h/.claude/plan-seen"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"; quiet "PU3"
has   "PU3  an older plan-seen is relabelled"  "relabel Max 20x -> Ultra" "$(plan_log "$h")"
hasnt "PU3b not logged as an upgrade"          " upgrade "                "$(plan_log "$h")"
has   "PU3c RENEWAL_TIME stays"                "RENEWAL_TIME=04:28"       "$(plan_conf "$h")"
has   "PU3d RENEWAL_DAY stays"                 "RENEWAL_DAY=14"           "$(plan_conf "$h")"
has   "PU3e plan-seen now says Ultra"          "Ultra"                    "$(cat "$h/.claude/plan-seen")"
[ -f "$h/.claude/plan-seen.named" ] && ok || bad "PU3f the profile is marked as named" "present" "absent"

# PU4: a Max 20x READ BY NAME that becomes Ultra is a real upgrade.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\n')"
set_profile "$h" default_claude_max_20x "Max 20x"; render "$h" "$(payload 22.5 41.2)"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"; quiet "PU4"
has   "PU4  a seen Max 20x -> Ultra is an upgrade" "upgrade Max 20x -> Ultra" "$(plan_log "$h")"
has   "PU4b and the anniversary moves"             "RENEWAL_DAY=$TODAY_DOM"   "$(plan_conf "$h")"

# PU5: back from Ultra to Max 5x is a downgrade: logged, nothing moved, drawn as Max 5x.
set_plan "$h" default_claude_max_5x; render "$h" "$(payload 22.5 41.2)"; quiet "PU5"
has     "PU5  Ultra -> Max 5x is a downgrade" "downgrade Ultra -> Max 5x" "$(plan_log "$h")"
has     "PU5b the anniversary is kept"        "anniversary kept"          "$(tail -1 "$h/.claude/plan-changes.log")"
render "$h" "$(payload 22.5 41.2)"
matches "PU5c drawn as Max 5x again"          "Max 5x \\("                "$L2"

# PU6: any other planDisplayName leaves the tier in charge - Max is labelled as before.
h=$(new_home); conf "$h" "RENEWAL_DAY=3"
set_profile "$h" default_claude_max_5x "Max"; render "$h" "$(payload 22.5 41.2)"; quiet "PU6"
matches "PU6  a non-Ultra name changes nothing"  "Max 5x \\("  "$L2"
h=$(new_home); conf "$h" "RENEWAL_DAY=3"
set_profile "$h" default_claude_max_20x "Max 20x"; render "$h" "$(payload 22.5 41.2)"
matches "PU6b nor does a Max 20x name"           "Max 20x \\(" "$L2"
h=$(new_home); conf "$h" "RENEWAL_DAY=3"
set_profile "$h" default_claude_max_20x "Ultralight"; render "$h" "$(payload 22.5 41.2)"
matches "PU6c a word that only starts with Ultra is not Ultra" "Max 20x \\(" "$L2"

matches "PU6d nor a name with more words"        "Max 20x \\(" "$(h=$(new_home); conf "$h" "RENEWAL_DAY=3"; set_profile "$h" default_claude_max_20x "Ultra Plus"; render "$h" "$(payload 22.5 41.2)"; printf '%s' "$L2")"
matches "PU6e nor one that only ends in Ultra"   "Max 20x \\(" "$(h=$(new_home); conf "$h" "RENEWAL_DAY=3"; set_profile "$h" default_claude_max_20x "Not Ultra"; render "$h" "$(payload 22.5 41.2)"; printf '%s' "$L2")"
matches "PU6f a stale Ultra next to the max_5x tier is Max 5x" "Max 5x \\(" "$(h=$(new_home); conf "$h" "RENEWAL_DAY=3"; set_profile "$h" default_claude_max_5x "Ultra"; render "$h" "$(payload 22.5 41.2)"; printf '%s' "$L2")"

# PU7: a TIER= override still wins over the name.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nTIER=Max 5x\n')"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"
matches "PU7  TIER= beats planDisplayName" "Max 5x \\(" "$L2"
equals  "PU7b and nothing is logged"       ""            "$(plan_log "$h")"

# PU8: Ultra -> (name missing for a moment) Max 20x -> Ultra inside an hour is a bounce.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\n')"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"
set_plan "$h" default_claude_max_20x;          render "$h" "$(payload 22.5 41.2)"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"; quiet "PU8"
has   "PU8  the snap-back to Ultra is a bounce" "bounce Max 20x -> Ultra" "$(plan_log "$h")"
has   "PU8b the anniversary is kept"            "RENEWAL_TIME=15:41"      "$(plan_conf "$h")"

# PU9: a redraw that loses the lock judges nothing, so it leaves no mark either: the next one,
# after the lock has gone stale, still sees a relabel (Codex review 2026-12-14).
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=14\nRENEWAL_TIME=04:28\n')"
printf '%s Max 20x\n' "$(( $(date +%s) - 600 ))" > "$h/.claude/plan-seen"
mkdir -p "$h/.claude/.plan-seen.lock"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"
[ -e "$h/.claude/plan-seen.named" ] && bad "PU9  a redraw that lost the lock leaves no mark" "absent" "present" || ok
touch -t 200001010000 "$h/.claude/.plan-seen.lock"
render "$h" "$(payload 22.5 41.2)"; quiet "PU9"
has   "PU9b the next redraw still relabels" "relabel Max 20x -> Ultra" "$(plan_log "$h")"
has   "PU9c and the time stays"             "RENEWAL_TIME=04:28"       "$(plan_conf "$h")"

# PU10: back to Max with the name left behind: the tier went to max_5x, the profile still says
# "Ultra". The tier wins: a downgrade, drawn as Max 5x (Codex review 2026-12-14).
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=3\nRENEWAL_TIME=15:41\n')"
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"
set_profile "$h" default_claude_max_5x Ultra;  render "$h" "$(payload 22.5 41.2)"; quiet "PU10"
has     "PU10 a stale name does not hide the downgrade" "downgrade Ultra -> Max 5x" "$(plan_log "$h")"
render "$h" "$(payload 22.5 41.2)"
matches "PU10b drawn as Max 5x"                         "Max 5x \\("                "$L2"

# PU11: the second Mac. This version sees the Ultra account as "Max 20x" for hours (no name in
# the profile until a /login), then the name appears: still a relabel, the renewal stays.
h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=14\nRENEWAL_TIME=04:28\n')"
set_plan "$h" default_claude_max_20x; render "$h" "$(payload 22.5 41.2)"
printf '%s Max 20x\n' "$(( $(date +%s) - 3600 ))" > "$h/.claude/plan-seen"
render "$h" "$(payload 22.5 41.2)"                        # the same-plan refresh judges it
set_profile "$h" default_claude_max_20x Ultra; render "$h" "$(payload 22.5 41.2)"; quiet "PU11"
has   "PU11 a nameless Max 20x that gains the name Ultra is a relabel" "relabel Max 20x -> Ultra" "$(plan_log "$h")"
has   "PU11b and the time stays"                                     "RENEWAL_TIME=04:28"       "$(plan_conf "$h")"
# ============================================================ 2. time grammar
section "RENEWAL_TIME: one grammar, and no arithmetic before it is checked"

for t in "ab:cd" "99:99" "15:" ":41" "1 5:41" "24:00" "-1:00"; do
    h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=%s\n' "$TODAY_DOM" "$t")"
    render "$h" "$(payload 22.5 41.2)"
    has  "T   [$t] degrades to the no-time behaviour" "Max 5x (today)" "$L2"
    quiet "T   [$t]"
done

h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=8:5\n' "$TODAY_DOM")"
render "$h" "$(payload 22.5 41.2)"
matches "T8  [8:5] is a real time, normalised to 08:05" "Max 5x \\((-[0-9]+[dhm]|today)" "$L2"

# The cache is a FILE ON DISK: an older version wrote two fields where there are now
# three, and anyone can edit it. It is the one route by which an unchecked time can still
# reach the arithmetic, so the grammar check in the drawing code is tested from HERE - not
# through the config file, which the single parser has already validated.
plant_cache() {   # $1 home, $2 the raw cache line
    local dir="$(cache_dir_of "$1")"
    mkdir -p "$dir"
    printf '%s' "$2" > "$dir/renew"
    # The cache is only consulted when it is NOT older than the config file.
    touch -t 200001010000 "$1/.claude/subscription.conf" 2>/dev/null
}

h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=23:59\n' "$TODAY_DOM")"
plant_cache "$h" "$(( $(date +%s) + 3600 )) 0"
render "$h" "$(payload 22.5 41.2)"
has     "T9  a two-field cache from an older version" "Max 5x (today)" "$L2"; quiet "T9"

h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=23:59\n' "$TODAY_DOM")"
plant_cache "$h" "$(( $(date +%s) + 3600 )) 0 ab:cd"
render "$h" "$(payload 22.5 41.2)"
has     "T10 a corrupt time in the cache does not reach the arithmetic" "Max 5x (today)" "$L2"
quiet   "T10"

h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=23:59\n' "$TODAY_DOM")"
plant_cache "$h" "$(( $(date +%s) + 3600 )) 0 99:99"
render "$h" "$(payload 22.5 41.2)"
has     "T11 an out-of-range time in the cache is refused, not counted down" "Max 5x (today)" "$L2"
quiet   "T11"

h=$(new_home); conf "$h" "$(printf 'RENEWAL_DAY=%s\nRENEWAL_TIME=23:59\n' "$TODAY_DOM")"
plant_cache "$h" "$(( $(date +%s) + 3600 )) 0 23:59"
render "$h" "$(payload 22.5 41.2)"
matches "T12 and a good time in the cache IS counted down" "Max 5x \\(-[0-9]+[hm]" "$L2"
quiet   "T12"

# ====================================================== 3. percentage grammar
section "The percentages arrive as input, not as a promise"

for p in 0 0.5 99.9 100; do
    h=$(new_home); render "$h" "$(payload "$p" "$p")"
    has  "P   [$p] is a number and must be drawn" "5h" "$L2"
    quiet "P   [$p]"
done

# A percentage above 100 is not a broken field, it is the limit exceeded: Claude Code
# computes this as `utilization * 100` and does not clamp it. Throwing it away used to
# delete the five-hour block at the one moment it is worth reading.
for p in 100.7 101 105 999; do
    h=$(new_home); render "$h" "$(payload "$p" 43)"
    has  "P   [$p] over the limit still draws the block" "5h" "$L2"
    has  "P   [$p] and reports nothing left"             "left 0%" "$L2"
    quiet "P   [$p]"
done

h=$(new_home); render "$h" "$(payload 1001 43)"
hasnt "P   [1001] a percentage in the thousands is not drawn" "left 0%" "$L2"

# A percentage this program cannot read must cost the PERCENTAGE, never the countdown.
# The reset time is the answer you want exactly when the other number is unusable.
for p in '"08"' '"."' '"1..2"' '"-3"' '"1e2"' 'null'; do
    h=$(new_home)
    now=$(date +%s)
    render "$h" "$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":12},"rate_limits":{"five_hour":{"used_percentage":%s,"resets_at":%s},"seven_day":{"used_percentage":43,"resets_at":%s}}}' "$p" "$((now+7000))" "$((now+300000))")"
    # Only the five-hour segment: everything up to the first separator.
    hasnt "P   [$p] the unreadable percentage is dropped" "left" "${L2%%│*}"
    matches "P   [$p] but the countdown survives it" "5h resets in [0-9]" "$L2"
    quiet "P   [$p]"
done

# Neither number readable: then there is nothing to say, and the block goes.
h=$(new_home)
now=$(date +%s)
render "$h" "$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":12},"rate_limits":{"five_hour":{"used_percentage":".","resets_at":"x"},"seven_day":{"used_percentage":43,"resets_at":%s}}}' "$((now+300000))")"
hasnt "P   neither figure readable: no five-hour block at all" "5h" "$L2"

# The window Claude Code drops from the payload once its reset instant has passed.
h=$(new_home)
now=$(date +%s)
render "$h" "$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":12},"rate_limits":{"seven_day":{"used_percentage":43,"resets_at":%s}}}' "$((now+300000))")"
hasnt "P   no five_hour key at all: nothing invented" "5h" "$L2"
has   "P   and the weekly block is untouched by its absence" "7d" "$L2"

h=$(new_home)
now=$(date +%s)
render "$h" "$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":12},"rate_limits":{"five_hour":{"used_percentage":22,"resets_at":"1/0"},"seven_day":{"used_percentage":41,"resets_at":%s}}}' "$((now+300000))")"
quiet "P   a division by zero smuggled in as a reset stamp"
hasnt "P   and nothing about division reaches the line" "division" "$L2"

section "The context bar: its colour follows how close auto-compaction is"

# Since Claude Code 2.1.336 used_percentage counts against the auto-compact window W, and
# compaction fires when 33,000 tokens are left: 83.5% of W on 200K, 91.75% on 400K, 96.7% on
# 1M. The bar is orange from 80% of the way to that point and red from 95%. The colour is read
# from the escape sequence that opens the bar itself, so a branch name or another block in the
# same colour cannot pass for it.
ctx_colour_of() {   # $1 used%, $2 total_input_tokens (empty: field absent), $3 env assignment -> CTX_COL
    local h raw bar i tok=""
    h=$(new_home)
    [ -n "${2:-}" ] && tok=$(printf ',"total_input_tokens":%s' "$2")
    printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":%s%s}}' "$1" "$tok" > "$h/in.json"
    raw=$(env -u CLAUDE_AUTOCOMPACT_PCT_OVERRIDE -u CLAUDE_CODE_MAX_OUTPUT_TOKENS ${3:-} \
          HOME="$h" TMPDIR="$h/tmp/" CC_STATUSLINE_LANG=en COLUMNS=200 bash "$SL" < "$h/in.json" 2>"$h/stderr.txt" | sed -n 1p)
    ERR=$(cat "$h/stderr.txt")
    bar=""
    for ((i=0; i<$1/10; i++)); do bar+="█"; done
    for ((; i<10; i++)); do bar+="░"; done
    case "$raw" in
        *$'\033[38;2;230;60;60m'"$bar $1%"*) CTX_COL=red ;;
        *$'\033[33m'"$bar $1%"*)             CTX_COL=orange ;;
        *$'\033[38;2;0;200;0m'"$bar $1%"*)   CTX_COL=green ;;
        *)                                   CTX_COL=none ;;
    esac
}

# The percentage is rounded, so the window is estimated from its SMALLER possible value:
# every boundary below can come half a point early, never late. Payloads are exact.
# A 400K window: compaction at 367,000 tokens (91.75%).
ctx_colour_of 72 288000; equals "K1  400K, 72%: green"                   "green"  "$CTX_COL"; quiet "K1"
ctx_colour_of 73 292000; equals "K2  400K, 73%: orange"                  "orange" "$CTX_COL"
ctx_colour_of 86 344000; equals "K3  400K, 86%: still orange"            "orange" "$CTX_COL"
ctx_colour_of 87 348000; equals "K4  400K, 87%: red, compaction is close" "red"   "$CTX_COL"
ctx_colour_of 87 349000; equals "K4b a rounded 87% just past the line is red, not late" "red" "$CTX_COL"

# A 200K window: compaction at 167,000 tokens (83.5%) - a fixed red at 85% would never be seen.
ctx_colour_of 66 132000; equals "K5  200K, 66%: green"                   "green"  "$CTX_COL"
ctx_colour_of 67 134000; equals "K6  200K, 67%: orange"                  "orange" "$CTX_COL"
ctx_colour_of 78 156000; equals "K7  200K, 78%: still orange"            "orange" "$CTX_COL"
ctx_colour_of 79 158000; equals "K8  200K, 79%: red, before compaction at 83.5%" "red" "$CTX_COL"

# A 1M window: compaction at 967,000 tokens (96.7%) - 85% is still far from it.
ctx_colour_of 76 760000; equals "K9  1M, 76%: green"                     "green"  "$CTX_COL"
ctx_colour_of 85 850000; equals "K10 1M, 85%: orange, not red"           "orange" "$CTX_COL"
ctx_colour_of 92 920000; equals "K11 1M, 92%: red"                       "red"    "$CTX_COL"

# The two environment variables that move the trigger, read the way Claude Code reads them.
ctx_colour_of 46 184000 CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50
equals "K12 400K, override 50: compaction at 47.5% of W, so 46% is red" "red" "$CTX_COL"; quiet "K12"
ctx_colour_of 46 184000 CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50.5
equals "K12b a decimal override counts" "red" "$CTX_COL"; quiet "K12b"
ctx_colour_of 46 184000 "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50junk"
equals "K12c a number followed by junk counts, as parseFloat reads it" "red" "$CTX_COL"; quiet "K12c"
ctx_colour_of 46 184000 "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=+50"
equals "K12d a leading plus sign counts, as parseFloat reads it" "red" "$CTX_COL"; quiet "K12d"
ctx_colour_of 46 184000 CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=abc
equals "K13 a nonsense override is ignored" "green" "$CTX_COL"; quiet "K13"
ctx_colour_of 46 184000 CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=1000
equals "K13b an override above 100 is ignored" "green" "$CTX_COL"; quiet "K13b"
ctx_colour_of 5 18400 CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=5
equals "K13c an early override is honoured at a low percentage too" "red" "$CTX_COL"; quiet "K13c"
ctx_colour_of 89 356000 CLAUDE_CODE_MAX_OUTPUT_TOKENS=8000
equals "K14 400K with a smaller output buffer: 89% is still orange" "orange" "$CTX_COL"
ctx_colour_of 89 356000 CLAUDE_CODE_MAX_OUTPUT_TOKENS=0
equals "K14b an output limit of zero is ignored, as Claude Code does" "red" "$CTX_COL"; quiet "K14b"
ctx_colour_of 89 356000 CLAUDE_CODE_MAX_OUTPUT_TOKENS=999999999999999999999999999
equals "K14c a huge output limit is ignored, silently" "red" "$CTX_COL"; quiet "K14c"
ctx_colour_of 85 100000000000000000
equals "K14d an absurd token count falls back instead of overflowing" "red" "$CTX_COL"; quiet "K14d"

# No token count (an older Claude Code): the fixed 70/85 of the agreed scale.
ctx_colour_of 69; equals "K15 no token count, 69%: green"  "green"  "$CTX_COL"
ctx_colour_of 70; equals "K16 no token count, 70%: orange" "orange" "$CTX_COL"
ctx_colour_of 84; equals "K17 no token count, 84%: orange" "orange" "$CTX_COL"
ctx_colour_of 85; equals "K18 no token count, 85%: red"    "red"    "$CTX_COL"; quiet "K18"

# The bracket is a warning: "62% (186K/300K)" plus a clamp, only when the auto-compact window W
# is SMALLER than the model window M, which the model label carries: "[Opus 5.5 - 1M]".
# W is not in the payload; it lies in 200t/(2p+1) < W <= 200t/(2p-1), the bounds are kept per
# session and intersected, and W is printed only once every value inside rounds to one figure
# at a step no bigger than a fifth of W.
CLAMP=$'\xf0\x9f\x97\x9c\xef\xb8\x8f'   # U+1F5DC + U+FE0F, byte for byte
ctx_size_of() {   # $1 used%, $2 tokens, $3 context_window_size, $4 lang, $5 model name, $6 session id, $7 home to reuse -> CTX_SIZE, MODEL_LBL, CTX_HOME
    local h raw tok="" win="" sid=""
    h=${7:-$(new_home)}; CTX_HOME=$h
    [ -n "${2:-}" ] && tok=$(printf ',"total_input_tokens":%s' "$2")
    [ -n "${3:-}" ] && win=$(printf ',"context_window_size":%s' "$3")
    [ -n "${6:-}" ] && sid=$(printf ',"session_id":"%s"' "$6")
    printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"%s"}%s,"context_window":{"used_percentage":%s%s%s}}' "${5:-O}" "$sid" "$1" "$tok" "$win" > "$h/in.json"
    raw=$(HOME="$h" TMPDIR="$h/tmp/" CC_STATUSLINE_LANG="${4:-en}" COLUMNS=200 bash "$SL" < "$h/in.json" 2>"$h/stderr.txt" | sed -n 1p)
    ERR=$(cat "$h/stderr.txt")
    raw=$(printf '%s' "$raw" | sed $'s/\033\\[[0-9;]*m//g')
    CTX_SIZE=$(printf '%s' "$raw" | sed "s/.* $1%//; s/ \\[.*//")
    MODEL_LBL=$(printf '%s' "$raw" | sed 's/.* \[\([^]]*\)\].*/\1/')
}
ctx_size_of 10 30000 1000000;  equals "CW1  300K auto-compact window on a 1M model: bracket and clamp"   " (30K/300K)$CLAMP"  "$CTX_SIZE"; quiet "CW1"
                               equals "CW1b the model label carries the model window"                  "O - 1M"             "$MODEL_LBL"
ctx_size_of 62 186000 1000000; equals "CW2  the same window later in the session"                      " (186K/300K)$CLAMP" "$CTX_SIZE"
ctx_size_of 3 30000 1000000;   equals "CW3  compaction at the model window: no bracket"                ""                   "$CTX_SIZE"
                               equals "CW3b ...and the label still says 1M"                            "O - 1M"             "$MODEL_LBL"
ctx_size_of 15 30000 200000;   equals "CW4  a 200K model compacting at 200K: no bracket"               ""                   "$CTX_SIZE"
                               equals "CW4b ...label 200K"                                             "O - 200K"           "$MODEL_LBL"
ctx_size_of 40 100000 1000000; equals "CW5  a window set to 250K, at 40%"                              " (100K/250K)$CLAMP" "$CTX_SIZE"
ctx_size_of 20 50000 1000000;  equals "CW5b ...at 20% it is 244K..256K, not yet known to a tenth"      ""                   "$CTX_SIZE"
ctx_size_of 62 186000 "";      equals "CW6  no model window: nothing to compare, no bracket"           ""                   "$CTX_SIZE"
                               equals "CW6b ...and the bare model name"                                "O"                  "$MODEL_LBL"
ctx_size_of 12 "" 200000;      equals "CW7  no token count (older Claude Code): no bracket"            ""                   "$CTX_SIZE"; quiet "CW7"
                               equals "CW7b ...the label still has the model window"                   "O - 200K"           "$MODEL_LBL"
ctx_size_of 12 "" "";          equals "CW8  neither field: no bracket, bare name"                      "|O"                 "$CTX_SIZE|$MODEL_LBL"; quiet "CW8"
ctx_size_of 1 3000 1000000;    equals "CW9  1% fits 200K..600K: ambiguous, so no bracket"              ""                   "$CTX_SIZE"
ctx_size_of 40 600000 1500000; equals "CW10 a fractional million keeps its decimal"                    "O - 1.5M"           "$MODEL_LBL"
ctx_size_of 40 600000 1500000 it; equals "CW11 Italian: decimal comma"                                 "O - 1,5M"           "$MODEL_LBL"
ctx_size_of 10 30000 0;        equals "CW12 a zero model window is ignored"                            "|O"                 "$CTX_SIZE|$MODEL_LBL"; quiet "CW12"
ctx_size_of 10 30000 '"abc"';  equals "CW13 a model window that is no number is ignored"               "|O"                 "$CTX_SIZE|$MODEL_LBL"; quiet "CW13"
ctx_size_of 100 400000 1000000; equals "CW14 clamped at 100%: no upper-bound guess, no bracket"        ""                   "$CTX_SIZE"; quiet "CW14"
ctx_size_of 12 "" 800;         equals "CW15 under a thousand: the plain number"                        "O - 800"            "$MODEL_LBL"
ctx_size_of 49 185500 1000000; equals "CW16 380K at 49%: 375K..382K rounds to no single figure, no bracket" ""               "$CTX_SIZE"
ctx_size_of 67 999499 2000000; equals "CW17 999,499 tokens stay in K"                                  " (999K/1.5M)$CLAMP" "$CTX_SIZE"
ctx_size_of 67 999500 2000000; equals "CW17b 999,500 tokens round up to 1M"                            " (1M/1.5M)$CLAMP"   "$CTX_SIZE"
ctx_size_of 80 1200000 2000000; equals "CW18 tokens past a million keep a decimal too"                 " (1.2M/1.5M)$CLAMP" "$CTX_SIZE"; quiet "CW18"
                               equals "CW18b ...and the model label 2M"                                "O - 2M"             "$MODEL_LBL"
ctx_size_of 3 30000 1000000 en "Opus 5.5 (1M context)"
equals "CW19 a display name that already says (1M context) does not say it twice" "Opus 5.5 - 1M" "$MODEL_LBL"

# The cases an adversarial review (Codex, 2026-12-05) built against "the roundest figure that fits".
ctx_size_of 10 31000 1000000;  equals "CW20 a 310K window at 10% is not printed as 300K"              ""                   "$CTX_SIZE"; quiet "CW20"
ctx_size_of 100 160000 1000000; equals "CW21 clamped at 100% past a 150K window: no 100K invented"     ""                   "$CTX_SIZE"
ctx_size_of 1 1000 200000;     equals "CW22 1% fits the 200K model window and 100K alike: no bracket"  ""                   "$CTX_SIZE"

# The bounds are remembered per session. W=380K: at 49% (185,500 tokens) it is 374,748..382,474,
# at 50% (191,000) 378,218..385,858 - alone the second rounds to 400K - and together 378,218..
# 382,474, which is 380K at the 5K step.
ctx_size_of 50 191000 1000000; equals "CW23 alone, 50% of 380K is only known to a fifth"              " (191K/400K)$CLAMP" "$CTX_SIZE"
ctx_size_of 49 185500 1000000 en O sess-a;            _h=$CTX_HOME
ctx_size_of 50 191000 1000000 en O sess-a "$_h"; equals "CW24 the same session remembers, and narrows it to 380K" " (191K/380K)$CLAMP" "$CTX_SIZE"; quiet "CW24"
ctx_size_of 50 191000 1000000 en O sess-b "$_h"; equals "CW25 another session does not inherit the record"         " (191K/400K)$CLAMP" "$CTX_SIZE"
ctx_size_of 3 30000 1000000 en O sess-a "$_h";   equals "CW26 bounds that stop overlapping (a new /autocompact) start again" "" "$CTX_SIZE"
ctx_size_of 49 185500 2000000 en O sess-a "$_h"; equals "CW27 a new model window starts the record again" "" "$CTX_SIZE"; quiet "CW27"
ctx_size_of 50 191000 1000000 en O 'x/../../y' "$_h"; equals "CW28 a session id with path characters is not used as a file name" " (191K/400K)$CLAMP" "$CTX_SIZE"; quiet "CW28"

# The follow-up review (Codex, 2026-12-05): a record that still overlaps after the window changed.
# W=700K at 90% leaves 696,133..703,910; back to the 1M model window, a compaction brings the
# conversation to 10,000 tokens (1%), whose bounds 666,667..2,000,000 overlap the old record.
ctx_size_of 90 630000 1000000 en O sess-c;           _h=$CTX_HOME
equals "CW29 700K at 90%: the warning"                     " (630K/700K)$CLAMP" "$CTX_SIZE"
ctx_size_of 1 10000 1000000 en O sess-c "$_h"
equals "CW30 back to 1M: a reading compatible with M shows no stale 700K" "" "$CTX_SIZE"; quiet "CW30"
ctx_size_of 3 30000 "" en "Opus 5 (1M context)"
equals "CW31 no model window: the (1M context) of the name is the only size, and stays" "Opus 5 (1M context)" "$MODEL_LBL"

# ==================================================================== 4. cost
section "The five-hour pace: how much sooner the quota dies than the window reopens"

# The colour is half the message, so the tests read the escape sequence, not just the text.
# Reading only the digits would let every band silently collapse into one colour.
pace_of() {   # $1 used%, $2 minutes to the reset -> PACE (text) and PACE_COL (name)
    local h now
    h=$(new_home); now=$(date +%s)
    render "$h" "$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":1},"rate_limits":{"five_hour":{"used_percentage":%s,"resets_at":%s},"seven_day":{"used_percentage":43,"resets_at":%s}}}' "$1" "$((now + $2 * 60))" "$((now + 300000))")"
    PACE=$(printf '%s' "$L2" | sed 's/ *│.*//' | sed 's/.*(\(.*\))/\1/')
    local raw seg
    raw=$(HOME="$h" TMPDIR="$h/tmp/" CC_STATUSLINE_LANG=en COLUMNS=200 bash "$SL" < "$h/in.json" 2>/dev/null | sed -n 2p)
    seg=${raw%%│*}
    case "$(printf '%s' "$seg" | grep -o $'\033\[[0-9;]*m(' | tail -1)" in
        $'\033[38;2;230;60;60m('*)    RGB=red ;;
        $'\033[38;2;255;165;0m('*)    RGB=amber ;;
        $'\033[33m('*)                RGB=yellow ;;
        $'\033[38;2;0;200;0m('*)      RGB=green ;;
        *)                            RGB=none ;;
    esac
    PACE_COL=$RGB
}

# The worked example this was specified from: 44% left, 2h16 to the reset -> +4m, on pace.
pace_of 56 136
equals "X1  the specified example reads +4m" "+4m" "$PACE"
equals "X1b and it is green"                 "green" "$PACE_COL"

# The two ends of a window, where a pace built on percentages alone goes wrong.
pace_of 0 300
equals "X2  a window just opened is level, not behind" "0m" "$PACE"
equals "X2b and green"                                 "green" "$PACE_COL"

pace_of 0 270
equals "X3  half an hour gone with nothing spent" "-30m" "$PACE"

pace_of 100 120
equals "X4  blocked, two hours of wall ahead" "red" "$PACE_COL"

pace_of 88 100
equals "X5  more than 45m too fast is red" "red" "$PACE_COL"

pace_of 70 120
equals "X6  half an hour too fast is amber" "amber" "$PACE_COL"

pace_of 50 160
equals "X7  nine minutes too fast is still on pace" "green" "$PACE_COL"

pace_of 20 200
equals "X8  forty minutes of slack is the edge of green" "green" "$PACE_COL"

pace_of 10 180
equals "X9  an hour and a half of slack: use more"  "yellow" "$PACE_COL"
equals "X9b and it says how much"                   "-1h 30m" "$PACE"

# Neither figure alone is enough to compute a pace, and inventing one is worse than none.
h=$(new_home); now=$(date +%s)
render "$h" "$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"O"},"context_window":{"used_percentage":1},"rate_limits":{"five_hour":{"used_percentage":".","resets_at":%s},"seven_day":{"used_percentage":43,"resets_at":%s}}}' "$((now+7000))" "$((now+300000))")"
hasnt "X10 an unreadable percentage draws no pace" "(" "${L2%%│*}"
matches "X10b but the countdown is still there" "5h resets in" "$L2"

h=$(new_home); render "$h" "$(payload 22 43 "x" "$(( $(date +%s) + 300000 ))")"
hasnt "X11 an unreadable reset draws no pace" "(" "${L2%%│*}"

section "Folding line two when the terminal is too narrow"

# Claude Code truncates a status line that overruns the width, so anything past the right
# edge is not merely ugly, it is GONE. Reported from a Mac kept at a large font.
widest() {   # the widest visible line among the quota lines
    local w=0 n line
    while IFS= read -r line; do
        n=${#line}
        [ "$n" -gt "$w" ] && w=$n
    done <<< "$(printf '%s' "$OUT" | sed -n '2,$p')"
    printf '%s' "$w"
}

h=$(new_home); conf "$h" "RENEWAL_DAY=$TOMORROW_DOM"
render_at 200 "$h" "$(payload 22.5 41.2)"
equals "W1  a wide terminal keeps everything on one line" "2" "$NLINES"

h=$(new_home); conf "$h" "RENEWAL_DAY=$TOMORROW_DOM"
render_at 60 "$h" "$(payload 22.5 41.2)"
[ "$NLINES" -gt 2 ] && ok || bad "W2  a narrow terminal folds" "more than 2 lines" "$NLINES"
w=$(widest)
[ "$w" -le 60 ] && ok || bad "W3  and no folded line overruns the width" "<= 60" "$w"
has   "W4  the block that used to fall off the edge is present" "Max 5x" "$OUT"
has   "W5  and so is the charge inside it" "Max 5x (" "$OUT"

# A block is never cut in half: each line either holds a whole block or starts a new one.
render_at 60 "$h" "$(payload 22.5 41.2)"
printf '%s' "$OUT" | sed -n '2,$p' | grep -q '│[[:space:]]*$' \
    && bad "W6  no line ends on a dangling separator" "no trailing │" "$(printf '%s' "$OUT" | sed -n '2,$p')" || ok

# No usable width: the old single line, unchanged. A machine whose status line has no
# controlling terminal must not fold at random, and neither must one reporting nonsense.
# `0` and `8` are the two ways to say "no answer here" that a test can force; the genuine
# no-controlling-terminal case cannot be produced portably from inside a test, which is
# why the fallback is written to be the DO-NOTHING branch rather than a guess.
h=$(new_home); conf "$h" "RENEWAL_DAY=$TOMORROW_DOM"
render_at 0 "$h" "$(payload 22.5 41.2)"
equals "W7  no usable width: nothing folds" "2" "$NLINES"

h=$(new_home); conf "$h" "RENEWAL_DAY=$TOMORROW_DOM"
render_at 8 "$h" "$(payload 22.5 41.2)"
equals "W8  an absurd width is ignored rather than obeyed" "2" "$NLINES"

section "The theoretical cost"

mktranscript() { printf '%s\n' "$2" > "$1"; }

h=$(new_home)
tr="$h/t.jsonl"
{
 echo '{"type":"assistant","message":{"model":"claude-opus-4-8","usage":{"input_tokens":1000,"output_tokens":2000,"cache_creation_input_tokens":500,"cache_read_input_tokens":100000}}}'
 echo '{"type":"assistant","message":{"model":"claude-sonnet-4-6","usage":{"input_tokens":50,"output_tokens":10}}}'
} > "$tr"
render "$h" "$(payload "" "" "" "" "$tr")"
has   "C1  an API key sums the transcript" '$0.32' "$L1"

render "$h" "$(payload 22.5 41.2 "" "" "$tr")"
hasnt "C2  a subscriber is never shown a price" '$' "$L1"

h=$(new_home); tr="$h/t.jsonl"
{
 echo '{"type":"assistant","message":{"model":"claude-opus-4-8","usage":{"input_tokens":1000000,"output_tokens":0}}}'
 echo '{"type":"assistant","message":{"model":"claude-opus-9-quantum","usage":{"input_tokens":100000000,"output_tokens":9000000}}}'
} > "$tr"
render "$h" "$(payload "" "" "" "" "$tr")"
hasnt "C3  one unpriced model abandons the whole sum" '$' "$L1"

h=$(new_home); tr="$h/t.jsonl"
echo '{"type":"assistant","message":{"model":"claude-haiku-4-5","usage":{"input_tokens":1000,"output_tokens":0}}}' > "$tr"
render "$h" "$(payload "" "" "" "" "$tr")"
has   "C4  a sum under a cent keeps four decimals" '$0.0008' "$L1"

h=$(new_home); tr="$h/t.jsonl"; : > "$tr"
render "$h" "$(payload "" "" "" "" "$tr")"
hasnt "C5  an empty transcript prices nothing" '$' "$L1"

# ================================================================= 5. publish
section "What lands on disk, and only when asked"

h=$(new_home); conf "$h" "$(printf 'PUBLISH_STATE=no\n')"
render "$h" "$(payload 22.5 41.2)"
for f in rate-limits.json quota-state; do
    [ -e "$h/.claude/$f" ] && bad "U   publishing off: no $f" "absent" "present" || ok
done
for d in rate-limits.d context-usage; do
    [ -e "$h/.claude/$d" ] && bad "U   publishing off: no $d/" "absent" "present" || ok
done
[ -e "$h/.claude/quota-origin" ] && ok \
    || bad "U   publishing off: quota-origin IS still written (declared in the README)" "present" "absent"

h=$(new_home); conf "$h" "$(printf 'PUBLISH_STATE=yes\n')"
render "$h" "$(payload 22.5 41.2)"
[ -e "$h/.claude/rate-limits.json" ] && ok || bad "U   publishing on: rate-limits.json" "present" "absent"
[ -e "$h/.claude/quota-state" ]     && ok || bad "U   publishing on: quota-state"     "present" "absent"

# ================================= 5a-bis. SESSION_JSON_DIR: the input, copied per session
section "SESSION_JSON_DIR: a copy of the input JSON, one file per session, only when asked"

sj_payload() {
    local now; now=$(date +%s)
    printf '{"session_id":"%s","workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"context_window":{"used_percentage":12},"rate_limits":{"five_hour":{"used_percentage":20,"resets_at":%s},"seven_day":{"used_percentage":41,"resets_at":%s}},"effort":{"level":"xhigh"}}' \
        "$1" "$((now + 7000))" "$((now + 300000))"
}
# Every file the redraw left under the throwaway home whose name carries the session id.
sj_found() { find "$1" -name "*$2*" 2>/dev/null | sort; }

h=$(new_home); conf "$h" "$(printf 'PUBLISH_STATE=yes\n')"
render "$h" "$(sj_payload sid-j1)"
equals "J1  no key: no copy anywhere" "" "$(sj_found "$h" sid-j1)"; quiet "J1"
_sj_off_l1=$L1; _sj_off_l2=$L2

h=$(new_home); conf "$h" "$(printf 'PUBLISH_STATE=yes\nSESSION_JSON_DIR=~/.claude/state/sj\n')"
render "$h" "$(sj_payload sid-j1)"
[ -f "$h/.claude/state/sj/sid-j1.json" ] && ok \
    || bad "J2  ~/ is the home: the copy is at <dir>/<session_id>.json" "present" "$(sj_found "$h" sid-j1)"
equals "J2b the copy is the input JSON, unchanged" "$(cat "$h/in.json")" "$(cat "$h/.claude/state/sj/sid-j1.json" 2>/dev/null)"
equals "J2c and nothing else carries its name (no temporary left)" "$h/.claude/state/sj/sid-j1.json" "$(sj_found "$h" sid-j1)"
equals "J2d the line itself is the same as without the key (line 1)" "$_sj_off_l1" "$L1"
equals "J2e the line itself is the same as without the key (line 2)" "$_sj_off_l2" "$L2"
# GNU first, as in Q7: GNU `stat -f` prints a whole filesystem report before failing.
equals "J2f the copy is readable by its owner only" "600" "$(stat -c %a "$h/.claude/state/sj/sid-j1.json" 2>/dev/null || stat -f %Lp "$h/.claude/state/sj/sid-j1.json" 2>/dev/null)"
equals "J2g a directory it creates is its owner's only" "700" "$(stat -c %a "$h/.claude/state/sj" 2>/dev/null || stat -f %Lp "$h/.claude/state/sj" 2>/dev/null)"
quiet "J2"
# A second redraw of the same session replaces the file, it does not append to it.
render "$h" "$(sj_payload sid-j1 | sed 's/"xhigh"/"low"/')"
equals "J3  a later redraw replaces the copy" "$(cat "$h/in.json")" "$(cat "$h/.claude/state/sj/sid-j1.json" 2>/dev/null)"

h=$(new_home); conf "$h" "$(printf 'SESSION_JSON_DIR=%s/abs dir\n' "$h")"
render "$h" "$(sj_payload sid-j4)"
[ -f "$h/abs dir/sid-j4.json" ] && ok || bad "J4  an absolute path, with a space in it" "present" "$(sj_found "$h" sid-j4)"

h=$(new_home); conf "$h" "$(printf 'SESSION_JSON_DIR=relative/dir\n')"
# Drawn from inside the throwaway home: a broken guard writes relative to the cwd, and that
# must land where the next search looks, never in the checkout the suite runs from.
ERR=$(cd "$h" && render "$h" "$(sj_payload sid-j5)" && printf '%s' "$ERR")
equals "J5  a relative path writes nothing" "" "$(sj_found "$h" sid-j5)$(sj_found "$PWD" sid-j5)"; quiet "J5"

h=$(new_home); conf "$h" "$(printf 'SESSION_JSON_DIR=~/.claude/state/sj\n')"
# `/../../x` is a path that resolves even behind the leading dot of the temporary name;
# `sid_bad` is merely outside the grammar. Either one written means the guard is gone.
render "$h" "$(sj_payload '/../../escaped')"
equals "J6  a session id that is a path writes nothing" "" "$(sj_found "$h" escaped)"; quiet "J6"
render "$h" "$(sj_payload 'sid_bad')"
equals "J6c a session id outside [A-Za-z0-9-] writes nothing" "" "$(sj_found "$h" sid_bad)"; quiet "J6c"
# The id is checked as Claude Code SENT it: the read that splits the fields trims spaces, and
# " sid-j7 " trimmed would overwrite the file of a session really called sid-j7.
render "$h" "$(sj_payload ' sid-j7 ')"
equals "J6d an id with spaces around it writes nothing" "" "$(sj_found "$h" sid-j7)"; quiet "J6d"
render "$h" "$(sj_payload '')"
equals "J6b no session id writes nothing" "" "$(find "$h/.claude/state/sj" -type f 2>/dev/null)"; quiet "J6b"

# ============================================ 5b. the printed figures, exported
section "quota-state carries the figures the line prints, for a reader that draws them elsewhere"

QR="$REPO/pacekeeper-quota"
h=$(new_home); conf "$h" "$(printf 'PUBLISH_STATE=yes\n')"
# A declared width, so the layout is the same wherever the suite runs: at 250 columns the seven-day
# pace sits in brackets on the weekly block, "(+29.6% | +2d 1h)". The patterns below read either shape.
COLUMNS=250 render "$h" "$(payload 90 80)"
qs=$(cat "$h/.claude/quota-state" 2>/dev/null)
equals "X1  the six original keys come first, in their order" \
    "day_idx balance over week_used_pct week_days ts" "$(printf '%s\n' "$qs" | sed -n '1,6p' | cut -d= -f1 | tr '\n' ' ' | sed 's/ $//')"
equals "X1b and the eight printed figures after them" \
    "five_pace_s five_pace_band week_pace_s week_pace_pp week_pace_band day_share week_span_s week_end_ts" \
    "$(printf '%s\n' "$qs" | sed -n '7,14p' | cut -d= -f1 | tr '\n' ' ' | sed 's/ $//')"
js=$(PACEKEEPER_STATE="$h/.claude/quota-state" "$QR" --json); rc=$?
equals "X2  the reader accepts them" "0" "$rc"
pp=$(printf '%s' "$OUT" | sed -n 's/.*[( ]\([+-][0-9.]*\)% | [+-][0-9].*/\1/p' | head -1)
[ -n "$pp" ] || bad "X3  the seven-day figure is on the line" "a figure" "$OUT"
has "X3  week_pace_pp is the printed seven-day figure ($pp)" "\"week_pace_pp\":${pp#+}," "$js"
sh=$(printf '%s' "$OUT" | sed -n 's/.* of \([0-9.]*\)%).*/\1/p' | head -1)
has "X4  day_share is the printed share of a day ($sh)" "\"day_share\":$sh," "$js"
has "X5  a fast five hours is too fast in band too" '"five_pace_band":"R"' "$js"
f5=$(printf '%s\n' "$qs" | sed -n 's/^five_pace_s=//p')
p5=$(printf '%s' "$OUT" | sed -n 's/.*(+\([0-9]*\)h \([0-9]*\)m).*/\1 \2/p' | head -1)
equals "X6  five_pace_s is the printed (+Hh Mm)" "$(( ${p5% *} * 3600 + ${p5#* } * 60 ))" "$f5"
printf 'day_idx=2\nbalance=1.0\nover=0\nweek_used_pct=20\nweek_days=7\nts=%s\n' "$(date +%s)" > "$h/old-state"
js=$(PACEKEEPER_STATE="$h/old-state" "$QR" --json); rc=$?
equals "X7  a quota-state from an older line still reads" "0" "$rc"
has "X7b and its missing figures are null" '"five_pace_s":null,"five_pace_band":null,"week_pace_s":null' "$js"
printf 'day_idx=2\nbalance=1.0\nover=0\nweek_used_pct=20\nweek_days=7\nts=%s\nfive_pace_band=Q\n' "$(date +%s)" > "$h/bad-state"
PACEKEEPER_STATE="$h/bad-state" "$QR" --json >/dev/null; rc=$?
equals "X8  a malformed figure makes the reading untrustworthy" "2" "$rc"
printf 'day_idx=2\nbalance=1.0\nover=0\nweek_used_pct=20\nweek_days=7\nts=%s\nweek_pace_s=600\nweek_pace_pp=-0.1\n' "$(date +%s)" > "$h/bad-state"
PACEKEEPER_STATE="$h/bad-state" "$QR" --json >/dev/null; rc=$?
equals "X9  a pace whose two units disagree in sign is refused" "2" "$rc"
txt_old=$(PACEKEEPER_STATE="$h/old-state" "$QR"); txt_new=$(PACEKEEPER_STATE="$h/.claude/quota-state" "$QR")
matches "X10 the text line is unchanged in shape" '^day 4/7 · 80% of the week used · over by 22\.9% · read [0-9]+s ago$' "$txt_new"

# ================================================== 5a. the readings log
section "The readings log: one line per NEW reading, kept across sessions"

# Why it exists: on 2026-11-15 the renewal at 00:15 could not be judged, because every file
# on disk held only the LAST reading of its session and the readings around midnight were
# gone. The log keeps them. A redraw repeating its numbers must add nothing (a session idle
# for hours would otherwise fill it), a changed number must add one line, and a drop the
# shared file refuses (same five-hour window, lower weekly figure) must still be logged:
# that refused drop is precisely a restart at renewal.
qlog() { cat "$1/.claude/quota-readings.log" 2>/dev/null; }
qlines() { qlog "$1" | grep -c ''; }
NOW=$(date +%s)
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
T1="$h/sess-aaaa1111-0000.jsonl"; F5=$((NOW + 7200)); W7=$((NOW + 300000))
render "$h" "$(payload 10 40 "$F5" "$W7" "$T1")"; quiet "Q1"
equals "Q1  the first reading of a session is one line"          "1" "$(qlines "$h")"
has    "Q1b it names the plan"                                   "plan=Max-5x" "$(qlog "$h")"
has    "Q1c and the weekly figure"                               "week=40%" "$(qlog "$h")"
has    "Q1d and the machine"                                     "host=$(hostname -s | tr ' ' _)" "$(qlog "$h")"
has    "Q1e and the session"                                     "session=sess" "$(qlog "$h")"
render "$h" "$(payload 10 40 "$F5" "$W7" "$T1")"
render "$h" "$(payload 10 40 "$F5" "$W7" "$T1")"
equals "Q2  a redraw that repeats its numbers adds nothing"      "1" "$(qlines "$h")"
render "$h" "$(payload 12 41 "$F5" "$W7" "$T1")"
equals "Q3  a moved weekly figure adds a line"                   "2" "$(qlines "$h")"
render "$h" "$(payload 0 0 "$F5" "$W7" "$T1")"; quiet "Q4"
equals "Q4  a drop the shared file refuses is still logged"      "3" "$(qlines "$h")"
has    "Q4b with the figure it read"                             "week=0%" "$(qlog "$h" | tail -1)"
# The script then adopts the higher five-hour figure another session published for the same
# window (12%), for DRAWING. The log line must keep the five-hour figure this reading carried.
has    "Q4d and the five-hour figure it read, not the adopted one" "five=0%" "$(qlog "$h" | tail -1)"
equals "Q4c while the shared file keeps the higher one"          "41" \
       "$(sed 's/.*"seven_day_used_pct":"\([^"]*\)".*/\1/' "$h/.claude/rate-limits.json")"
T2="$h/sess-bbbb2222-0000.jsonl"
render "$h" "$(payload 12 41 "$F5" "$W7" "$T2")"
equals "Q5  a second session logs its own first reading"         "4" "$(qlines "$h")"
render "$h" "$(payload 12 41 "$F5" $((W7 + 604800)) "$T2")"
has    "Q6  a new weekly deadline adds a line"                   "$(date -r $((W7 + 604800)) '+%Y-%m-%dT%H:%M' 2>/dev/null || date -d @$((W7 + 604800)) '+%Y-%m-%dT%H:%M')" "$(qlog "$h" | tail -1)"
# GNU first: BSD rejects `-c` with nothing on stdout, while GNU `stat -f` prints a whole
# filesystem report before failing, which would end up in the captured value.
[ "$(stat -c %a "$h/.claude/quota-readings.log" 2>/dev/null || stat -f %Lp "$h/.claude/quota-readings.log")" = 600 ] \
    && ok || bad "Q7  the log is private to its owner" "600" "other"

# Publishing off writes no log, like every other per-session file.
h=$(new_home); conf "$h" "PUBLISH_STATE=no"
render "$h" "$(payload 10 40 "$F5" "$W7" "$h/sess-cccc.jsonl")"
[ -e "$h/.claude/quota-readings.log" ] && bad "Q8  publishing off: no readings log" "absent" "present" || ok

# Past 2 MiB the log moves aside and starts again: bounded, and the old lines are kept once.
# The fixture is made of LINES, and the sizes are checked, not the line count alone: a copy
# instead of a rename would also leave one new line at the bottom of a log still 2 MiB big.
qsize() { wc -c < "$1" 2>/dev/null | tr -d ' '; }
qfill() { python3 -c "import sys; sys.stdout.write(('x' * 99 + '\\n') * 22000)" > "$1/.claude/quota-readings.log"; }
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"; qfill "$h"
render "$h" "$(payload 10 40 "$F5" "$W7" "$h/sess-dddd.jsonl")"; quiet "Q9"
equals "Q9  past the limit the log starts again"                 "1" "$(qlines "$h")"
equals "Q9b the previous log is kept whole as .1"                "2200000" "$(qsize "$h/.claude/quota-readings.log.1")"
[ "$(qsize "$h/.claude/quota-readings.log")" -lt 1000 ] && ok \
    || bad "Q9c and the active log is small again" "< 1000 bytes" "$(qsize "$h/.claude/quota-readings.log")"
[ -e "$h/.claude/quota-readings.log.rotating" ] && bad "Q9d the rotation lock is released" "absent" "present" || ok

# Another session rotating right now (a fresh lock) is left alone: no rename, the line is
# simply appended. A lock a minute old belongs to a dead process and is taken over.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"; qfill "$h"; mkdir "$h/.claude/quota-readings.log.rotating"
render "$h" "$(payload 10 40 "$F5" "$W7" "$h/sess-eeee.jsonl")"; quiet "Q10"
[ -e "$h/.claude/quota-readings.log.1" ] && bad "Q10 a lock held by another session stops the rename" "no .1" ".1 present" || ok
equals "Q10b and the line is appended all the same"               "22001" "$(qlines "$h")"
touch -t "$(date -r $((NOW - 120)) '+%Y%m%d%H%M.%S' 2>/dev/null || date -d @$((NOW - 120)) '+%Y%m%d%H%M.%S')" \
    "$h/.claude/quota-readings.log.rotating"
render "$h" "$(payload 11 41 "$F5" "$W7" "$h/sess-eeee.jsonl")"; quiet "Q10c"
equals "Q10d a dead lock is taken over and the log rotates"      "1" "$(qlines "$h")"

# ================================================== 5b. the mid-window restart
section "A counter that restarts in the middle of its window"

# The headline feature, exercised through the front door: two renders sharing one weekly
# deadline, with the counter dropping between them. It has to hold WITH PUBLISHING OFF,
# which is the default answer to the install question - the drop used to be judged only
# against `rate-limits.json`, a file that publishing off never writes, so the whole thing
# was quietly inert for anyone who took the default. The five-hour stamps deliberately
# differ by a minute: inside one five-hour window a drop loses the freshness comparison,
# which is a separate limitation and not what this case is about.
NOW=$(date +%s)
for pub in no yes; do
    h=$(new_home); conf "$h" "PUBLISH_STATE=$pub"
    WREset=$((NOW + 345600))
    render "$h" "$(payload 10 40 $((NOW + 7200)) "$WREset")"
    has "W1-$pub  a full window reads as seven days"        "d4/7" "$L2"
    render "$h" "$(payload 10 2 $((NOW + 7260)) "$WREset")"
    has "W2-$pub  the restart shortens the denominator"     "d1/4" "$L2"
    has "W3-$pub  and the daily share shrinks with it"      "today still 23.0%" "$L2"
    quiet "W4-$pub"
done

# A DROP THAT LANDS HIGH IS NOT A RESTART. The case above only ever exercised a counter that
# fell to near zero, so the branch was free to ignore where the fall LANDED - and it did.
# Measured on a live machine 2026-09-11 at 00:10, with the numbers below: the figure fell from
# 82% to 72% at an unchanged weekly deadline, the branch called it a restart, and a window with
# 1d7h left in it was declared the whole allowance. `d6/7 (today still 13.7%)` became
# `d1/2 (today over by 22.0%)`, and the spend guard that reads those figures turned RED - it
# would have denied every launch of that night on a number that was never true.
# The five-hour stamp advances between the two renders on purpose: that is what a fresh
# five-hour window looks like, and it is what let the lower weekly figure win the freshness
# comparison in the first place. Without it this case cannot happen at all.
NOW=$(date +%s)
for pub in no yes; do
    h=$(new_home); conf "$h" "PUBLISH_STATE=$pub"
    WREset=$((NOW + 113000))                       # 1d 7h left: day 6 of 7
    render "$h" "$(payload 90 82 $((NOW + 300)) "$WREset")"
    has "W5-$pub  before the drop, day six of seven"        "d6/7" "$L2"
    render "$h" "$(payload 3 72 $((NOW + 17000)) "$WREset")"
    has "W6-$pub  a drop landing at 72% is NOT a restart"   "d6/7" "$L2"
    has "W7-$pub  so the daily share stays a seventh"       "today still 13.7%" "$L2"
    hasnt "W8-$pub  and nothing reads as overspent"         "today over by" "$L2"
    quiet "W9-$pub"
done

# A WINDOW THAT IS NOT A WHOLE NUMBER OF DAYS. The restart case above uses an exact four-day
# span, so a share computed from the bucket COUNT (100/4) and one computed from the SECONDS
# (100*86400/345600) are the same 25% and the case can never tell them apart. Measured
# 2026-09-15 after a plan upgrade at 00:27: a 4d7h window became five 20% buckets and the
# 7.5-hour first bucket got a whole day's share - `today still 10.0%` where the clock says
# +0.5%. Here: 4.5 days -> still five buckets (d1/5), but a full day is worth 22.2%, not 20%,
# so with 2% used and four full days after today the balance is 100 - 4*22.2 - 2 = 9.1, not
# the 18.0 the bucket count gave.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
WREset=$((NOW + 388800))                           # 4.5 days
render "$h" "$(payload 10 40 $((NOW + 7200)) "$WREset")"
render "$h" "$(payload 10 2 $((NOW + 7260)) "$WREset")"
has   "W11  a 4.5-day window still counts five buckets"          "d1/5" "$L2"
has   "W12  but a full day's share follows the clock"            "today still 9.1%" "$L2"
hasnt "W13  and the bucket-count share is gone"                  "today still 18.0%" "$L2"
quiet "W14"

# ================================================== 5c. the yardstick in the bracket
section "The daily share printed next to the balance"

# `today still 7.8%` reads the same whether a day is worth a seventh or a quarter of the
# window, and on 2026-09-17 - day 4 of a 5-day window after a plan upgrade - the share had
# to be worked out by hand. So the bracket now says what the balance is measured against.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
render_at 200 "$h" "$(payload 10 40 $((NOW + 7200)) $((NOW + 345600)))"
has   "S1  a full week measures the day against a seventh"      "today still 17.1% of 14.3%" "$L2"
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
WREset=$((NOW + 388800))                           # 4.5 days, as in W11-W13
render_at 200 "$h" "$(payload 10 40 $((NOW + 7200)) "$WREset")"
render_at 200 "$h" "$(payload 10 2 $((NOW + 7260)) "$WREset")"
has   "S2  a restarted window measures it against the real day"  "today still 9.1% of 22.2%" "$L2"
render_at 200 "$h" "$(payload 10 90 $((NOW + 7320)) "$WREset")"
has   "S3  and the yardstick stays when the balance is negative" "today over by 78.9% of 22.2%" "$L2"
quiet "S4"

# THE SHARE IS THE FIRST THING TO GO ON A NARROW TERMINAL. With it the seven-day block is
# about 66 columns, and a block that does not fit is cut at the edge, not wrapped: on a
# 60-column terminal the bracket goes back to the 1.3.x form rather than lose its closing
# half. An unknown width keeps the full form, like the pace bracket does.
h=$(new_home); conf "$h" "RENEWAL_DAY=$TOMORROW_DOM"
render_at 60 "$h" "$(payload 22.5 41.2)"
has   "S5  a 60-column terminal keeps the balance"               "today still" "$OUT"
hasnt "S6  and drops the yardstick"                              " of 14.3%" "$OUT"
render_at 120 "$h" "$(payload 22.5 41.2)"
has   "S7  a 120-column terminal keeps the yardstick"            " of 14.3%" "$OUT"
render "$h" "$(payload 22.5 41.2)"
has   "S8  and so does an unknown width"                         " of 14.3%" "$OUT"

# ================================================== 5c-ter. the seven-day pace in two units
section "The seven-day pace in percentage points as well as in time"

# Ema, 2026-11-20: the time figure alone (`+7h 8m`) does not say how far above the average
# that is in the unit the rest of the block speaks, so the bracket carries both:
# `(+4.2% | +7h 8m)`. The average spends the 100% evenly over the span; the distance from
# it, in points, is 100 * pace / span - the same fact as the time, never a second opinion.
h=$(new_home); conf "$h" "PUBLISH_STATE=no"
NOW=$(date +%s)
render_at 200 "$h" "$(payload 20 93 $((NOW + 7200)) $((NOW + 67980)))"
has   "PP1  the reported case: 93% used with 18h53m left"          "(+4.2% | +7h " "$L2"
render_at 200 "$h" "$(payload 20 10 $((NOW + 7200)) $((NOW + 302400)))"
has   "PP2  behind the average, both halves carry the minus"       "(-40.0% | -2d 19h)" "$L2"
render_at 200 "$h" "$(payload 20 50 $((NOW + 7200)) $((NOW + 302400)))"
has   "PP3  exactly on the average there is no sign to give"       "(0% | 0h)" "$L2"
COLUMNS=200 render_lang it "$h" "$(payload 20 93 $((NOW + 7200)) $((NOW + 67980)))"
has   "PP4  the points use the decimal separator of the language"  "(+4,2% | +7h " "$L2"
quiet "PP5"
# After a restart of the counter the average runs over the REAL span, not a full week:
# 2% used at the start of a 4.5-day window is 2.0 points ahead, where a seven-day
# denominator would print 1.3.
h=$(new_home); conf "$h" "PUBLISH_STATE=no"
WREset=$((NOW + 388800))
render_at 200 "$h" "$(payload 10 40 $((NOW + 7200)) "$WREset")"
render_at 200 "$h" "$(payload 10 2 $((NOW + 7260)) "$WREset")"
has   "PP6  a restarted window measures the points on its own span" "(+2.0% | +2h " "$L2"
# The standalone form, used when the bracket does not fit, carries both units too.
h=$(new_home); conf "$h" "PUBLISH_STATE=no"
render_at 80 "$h" "$(payload 20 93 $((NOW + 7200)) $((NOW + 67980)))"
has   "PP7  the block of its own on a narrow terminal keeps both"  "pace +4.2% | +7h " "$OUT"
quiet "PP8"

# ================================================== 5c-bis. a restart announced in advance
section "A restart announced in advance: RESET_AT_RENEWAL"

# A plan change restarts the weekly counter at the billing instant while the weekly deadline
# stays put (2026-09-03, 2026-09-15). Detection sees it only afterwards, so the days BEFORE
# it were measured against seven days when the 100% only had to last until the renewal.
# The instant is given to the minute, so the span is a few seconds short of a whole number of
# days: the assertions below are chosen so that cannot move them.
at() { py "import datetime;t=datetime.datetime.now()+datetime.timedelta(seconds=$1);print(t.strftime('$2'))"; }
NOW=$(date +%s)
# Before: deadline in 4.5 days (nominal origin 2.5 days ago), renewal in 2.5 days.
# The window becomes the 5 days origin -> renewal: day 3 of 5, a day worth 20% of it.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at 216000 %H:%M)
RESET_AT_RENEWAL=$(at 216000 %Y-%m-%d)"
render_at 200 "$h" "$(payload 10 30 $((NOW + 7200)) $((NOW + 388800)))"
has   "R1  before the renewal the window ends there"          "d3/5" "$L2"
has   "R2  and a full day is a fifth of it"                   " of 20.0%" "$L2"
has   "R3  the countdown runs to the renewal"                 "resets in 2d 11h" "$L2"
hasnt "R4  not to the nominal deadline"                       "resets in 4d" "$L2"
grep -q '^week_days=5$' "$h/.claude/quota-state" && ok \
    || bad "R5  the spend guard is handed the short window too" "week_days=5" "$(cat "$h/.claude/quota-state" 2>/dev/null)"
quiet "R6"

# After: renewal a day ago, deadline in 3.5 days. The counter restarted at the renewal, so
# the window is the 4.5 days renewal -> deadline, a day of which has gone: day 2 of 5 rather
# than day 4 of 7.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
render_at 200 "$h" "$(payload 10 5 $((NOW + 7200)) $((NOW + 302400)))"
has   "R7  after the renewal the window starts there"         "d2/5" "$L2"
has   "R8  and a full day is worth 4.5 days of it"            " of 22.2%" "$L2"
quiet "R9"

# The same restart, seen LATE: this machine drew nothing between a reading before the renewal
# (90%) and now (5%). Detection must date the restart at the announced instant, not at the
# moment it first noticed it - measured 2026-10-15: d1/2 here, d2/3 on the machine that was on.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"90","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 172800)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 5 $((NOW + 7200)) $((NOW + 302400)))"
has   "R13 a restart seen late is dated at the announced renewal" "d2/5" "$L2"
quiet "R13"
# Without the announcement the late sighting stays the origin: d1/4, the conservative side.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"90","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 172800)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 5 $((NOW + 7200)) $((NOW + 302400)))"
has   "R14 with no announcement the restart is dated now"       "d1/4" "$L2"

# A STALE shared file must not backdate past a restart already on record. Publication off, a
# rate-limits.json from two days ago at 90% for the same deadline, a restart recorded 6 hours
# ago at 5%, 5% now. Backdating to the renewal (a day ago) would read d2/5, a day too generous;
# the recorded restart and the fallback to `now` both give d1/4.
h=$(new_home)
conf "$h" "PUBLISH_STATE=no
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"stamp":%s,"five_hour_used_pct":"10","seven_day_used_pct":"90","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"old"}\n' \
    $((NOW - 172800)) $((NOW - 160000)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"5","stamp":%s}\n' \
    $((NOW - 21600)) $((NOW + 302400)) $((NOW - 3600)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 5 $((NOW + 7200)) $((NOW + 302400)))"
has   "R15 a stale shared reading never backdates past a known restart" "d1/4" "$L2"
quiet "R15"

# The announcement is NOT confirmed: the counter reads 41% after the instant (an account whose
# plan did not change, carrying the same line - measured 2026-10-15). Seven days, not a window
# starting at the renewal: d4/7 rather than d2/5.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
render_at 200 "$h" "$(payload 10 41 $((NOW + 7200)) $((NOW + 302400)))"
has   "R16 an announcement the counter contradicts changes nothing" "d4/7" "$L2"
quiet "R16"
# And once judged it stays judged: the same account a little later, still 7 days.
render_at 200 "$h" "$(payload 10 42 $((NOW + 7200)) $((NOW + 302400)))"
has   "R17 and a later reading does not revive it"                 "d4/7" "$L2"

# Seen late AND after the counter climbed past the landing bar: 90% before the instant, 20% at
# the first reading after it. The drop is the evidence; the restart is dated at the instant.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"90","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 172800)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 20 $((NOW + 7200)) $((NOW + 302400)))"
has   "R18 a restart seen late above the landing bar is still dated" "d2/5" "$L2"

# A quota-origin without a stamp (hand-made, or damaged): its time is unknown, so the landing
# bar decides - 5% after the instant is accepted.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"5"}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 5 $((NOW + 7200)) $((NOW + 302400)))"
has   "R19 a reading of unknown time lets the landing bar decide"    "d2/5" "$L2"
quiet "R19"

# A rejected announcement does not come back through a stale shared file. Publication off; the
# shared file is from before the instant (90%); quota-origin judged and rejected it an hour after
# the instant (41%). A real restart now (5%) is dated now, not backdated to the announcement.
h=$(new_home)
conf "$h" "PUBLISH_STATE=no
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"stamp":%s,"five_hour_used_pct":"10","seven_day_used_pct":"90","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"old"}\n' \
    $((NOW - 172800)) $((NOW - 160000)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"41","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 82800)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 5 $((NOW + 7200)) $((NOW + 302400)))"
has   "R20 a rejected announcement is not revived by a stale shared file" "d1/4" "$L2"

# A restart seen late after some use: 25% before the instant, 20% at the first reading after it
# (0% at the restart, 20 points spent since). A 5-point drop is enough evidence: refusing it
# keeps seven days and hands back budget the old counter spent - the permissive side. The cost,
# accepted on purpose: a small server correction across the instant on an unchanged plan
# (42% -> 41%) is taken for a restart too, and that errs stingy.
h=$(new_home)
conf "$h" "PUBLISH_STATE=no
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"25","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 172800)) > "$h/.claude/quota-origin"
render_at 200 "$h" "$(payload 10 20 $((NOW + 7200)) $((NOW + 302400)))"
has   "R21 any drop across the instant confirms an announcement"   "d2/5" "$L2"

# A session idle for over five hours keeps redrawing the numbers of its last call: no live
# five-hour window. It draws them, and writes none of them (measured 2026-10-15: 77% and 74%
# from sessions idle since before a restart, published over a live 8%).
for spec in "W1|missing|" "W2|past|$((NOW - 600))"; do
    id=${spec%%|*}; rest=${spec#*|}; why=${rest%%|*}; r5=${rest#*|}
    h=$(new_home)
    conf "$h" "PUBLISH_STATE=yes"
    printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"9","stamp":%s}\n' \
        $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 60)) > "$h/.claude/quota-origin"
    before=$(cat "$h/.claude/quota-origin")
    if [ -z "$r5" ]; then
        P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"rate_limits":{"seven_day":{"used_percentage":77,"resets_at":%s}}}' $((NOW + 302400)))
    else
        P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"rate_limits":{"five_hour":{"used_percentage":40,"resets_at":%s},"seven_day":{"used_percentage":77,"resets_at":%s}}}' "$r5" $((NOW + 302400)))
    fi
    render_at 200 "$h" "$P"
    has   "$id  a five-hour window $why: the weekly figure is still drawn" "23%" "$L2"
    equals "$id  and quota-origin is not touched" "$before" "$(cat "$h/.claude/quota-origin")"
    [ -e "$h/.claude/rate-limits.json" ] && bad "$id  and no rate-limits.json is written" "absent" "$(cat "$h/.claude/rate-limits.json")" || ok
    [ -e "$h/.claude/quota-state" ] && bad "$id  and no quota-state is written" "absent" "$(cat "$h/.claude/quota-state")" || ok
    quiet "$id"
done

# The exception: the same payload from a session whose transcript was written a minute ago (a
# response that landed just before its five-hour window closed) is recent, and is published.
# One written an hour ago is not. And one whose FILE was touched a minute ago while its last
# dated entry is 19 hours old (W5: Claude Code rewrites the undated `cost-state` tail of idle
# transcripts - measured 2026-11-01) is not recent either.
# A transcript as Claude Code writes it: a dated entry $1 seconds old, then the undated tail.
transcript_dated() {
    printf '{"type":"assistant","timestamp":"%s"}\n{"type":"cost-state","totalDuration":1}\n' \
        "$(py "import datetime;print((datetime.datetime.now(datetime.timezone.utc)-datetime.timedelta(seconds=$1)).strftime('%Y-%m-%dT%H:%M:%S.000Z'))")" > "$2"
}
# W6: the same 19-hour-old entry carrying a timestamp of its own 30 s old inside a tool result.
transcript_nested() {
    py "import datetime,json
n=datetime.datetime.now(datetime.timezone.utc)
f=lambda s:(n-datetime.timedelta(seconds=s)).strftime('%Y-%m-%dT%H:%M:%S.000Z')
print(json.dumps({'type':'user','timestamp':f(68400),'toolUseResult':{'structuredContent':{'timestamp':f(30)}}}))
print(json.dumps({'type':'cost-state','totalDuration':1}))" > "$2"
}
for spec in "W3|60|60|yes" "W4|3600|3600|no" "W5|30|68400|no" "W6|30|nested|no"; do
    id=${spec%%|*}; rest=${spec#*|}; age=${rest%%|*}; rest=${rest#*|}; dated=${rest%%|*}; pub=${rest#*|}
    h=$(new_home)
    conf "$h" "PUBLISH_STATE=yes"
    tr="$h/t.jsonl"
    if [ "$dated" = nested ]; then transcript_nested 0 "$tr"; else transcript_dated "$dated" "$tr"; fi
    touch -t "$(at -"$age" %Y%m%d%H%M.%S)" "$tr"
    P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","rate_limits":{"seven_day":{"used_percentage":64,"resets_at":%s}}}' "$tr" $((NOW + 302400)))
    render_at 200 "$h" "$P"
    if [ "$pub" = yes ]; then
        grep -q '"seven_day_used_pct":"64"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
            || bad "$id  a transcript written ${age}s ago: the reading is published" "64 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
    else
        [ -e "$h/.claude/rate-limits.json" ] && bad "$id  a transcript written ${age}s ago: nothing published" "absent" "$(cat "$h/.claude/rate-limits.json")" || ok
    fi
    quiet "$id"
done

# A TRANSCRIPT WRITTEN A MINUTE AGO DOES NOT MAKE AN OLD READING NEW. Measured 2026-11-01:
# after the five-hour window closed at 05:20, two idle sessions overwrote the shared file in
# turn every minute until 08:33 - 22% (the live figure) and 7% (a session idle since 13:31 the
# day before). Claude Code rewrites the last line of an idle transcript (`cost-state`), so the
# exception above let both through, and every 22 -> 7 passed the restart rule: the week was
# moved to 08:34 and read d1/6 instead of d2/7, on a counter that never went down.
# W5 stops that at the dating. These two cases check the second line of defence, should the
# dating be fooled again: a reading with no live five-hour window and a transcript whose last
# dated entry is 30 s old must still not lower the shared figure, write quota-state from it or
# move the origin - with publication on (Y1) and off (Y2, judged against `seen_pct`).
# Since 2026-12-14 a MODEL RESPONSE 30 s old with no five-hour block is a live reading (Ultra,
# a plan without the window): a restart-shaped drop from it is believed (UL1). What still dates
# nothing is a LOCAL entry after an old response, which is the case these two now build.
# A dated LOCAL entry (a slash command, a `!` line) 30 s old after a response 19 hours old.
transcript_local() {
    py "import datetime,json
n=datetime.datetime.now(datetime.timezone.utc)
f=lambda s:(n-datetime.timedelta(seconds=s)).strftime('%Y-%m-%dT%H:%M:%S.000Z')
print(json.dumps({'type':'assistant','timestamp':f(68400),'message':{'model':'claude-opus-5-5'}}))
print(json.dumps({'type':'user','timestamp':f($1),'message':{'content':'<local-command-stdout>ok</local-command-stdout>'}}))
print(json.dumps({'type':'cost-state','totalDuration':1}))" > "$2"
}
for spec in "Y1|yes" "Y2|no"; do
    id=${spec%%|*}; pubon=${spec#*|}
    h=$(new_home)
    conf "$h" "PUBLISH_STATE=$pubon"
    tr="$h/t.jsonl"; transcript_local 30 "$tr"
    if [ "$pubon" = yes ]; then
        printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"22","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"live"}\n' \
            $((NOW - 60)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
    fi
    printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"22","stamp":%s}\n' \
        $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 60)) > "$h/.claude/quota-origin"
    origin_before=$(sed -E 's/.*"origin_ts":([0-9]+).*/\1/' "$h/.claude/quota-origin")
    P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","rate_limits":{"seven_day":{"used_percentage":7,"resets_at":%s}}}' "$tr" $((NOW + 302400)))
    render_at 200 "$h" "$P"
    equals "$id  a stale 7% behind a fresh LOCAL entry does not move the week" "$origin_before" \
        "$(sed -E 's/.*"origin_ts":([0-9]+).*/\1/' "$h/.claude/quota-origin")"
    if [ "$pubon" = yes ]; then
        grep -q '"seven_day_used_pct":"22"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
            || bad "$id  and the shared 22% is not overwritten by it" "22 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
        [ -e "$h/.claude/quota-state" ] && bad "$id  and no quota-state is written from it" "absent" "$(cat "$h/.claude/quota-state")" || ok
    fi
    quiet "$id"
done
# The other direction: the same drop from a reading WITH a live five-hour window is a restart,
# and still moves the origin. Without this the case above passes on a rule that never fires.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"22","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"live"}\n' \
    $((NOW - 60)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"22","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 60)) > "$h/.claude/quota-origin"
origin_before=$(sed -E 's/.*"origin_ts":([0-9]+).*/\1/' "$h/.claude/quota-origin")
render_at 200 "$h" "$(payload 3 1 $((NOW + 7200)) $((NOW + 302400)))"
origin_after=$(sed -E 's/.*"origin_ts":([0-9]+).*/\1/' "$h/.claude/quota-origin")
[ "$origin_after" -gt "$origin_before" ] 2>/dev/null && ok \
    || bad "Y3  a live reading at 1% after 22% is still a restart" "origin later than $origin_before" "$origin_after"
quiet "Y3"
# AN ANNOUNCEMENT IS NOT CONSUMED BY A READING THAT MAY NOT JUDGE IT (Codex review, 2026-11-01).
# Same setting as R21, with no shared file yet: a response just past its five-hour window
# publishes 20% after the announced instant without entering the restart block; the next live
# reading (21%) must still be judged as the first one after the instant, against `seen_pct`.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"25","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 172800)) > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 20 "$tr"
P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","rate_limits":{"seven_day":{"used_percentage":20,"resets_at":%s}}}' "$tr" $((NOW + 302400)))
render_at 200 "$h" "$P"
grep -q '"seven_day_used_pct":"20"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "Y4  the reading past its window is published" "20 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
render_at 200 "$h" "$(payload 10 21 $((NOW + 7200)) $((NOW + 302400)))"
has   "Y4  and the next live reading still judges the announcement" "d2/5" "$L2"
quiet "Y4"
# Y5: the same, with the five-hour block present but already past instead of missing.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -86400 %H:%M)
RESET_AT_RENEWAL=$(at -86400 %Y-%m-%d)"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"25","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 172800)) > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 20 "$tr"
P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","rate_limits":{"five_hour":{"used_percentage":40,"resets_at":%s},"seven_day":{"used_percentage":20,"resets_at":%s}}}' "$tr" $((NOW - 30)) $((NOW + 302400)))
render_at 200 "$h" "$P"
grep -q '"seven_day_used_pct":"20"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "Y5  the reading with a past five-hour deadline is published" "20 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
render_at 200 "$h" "$(payload 10 21 $((NOW + 7200)) $((NOW + 302400)))"
has   "Y5  and the next live reading still judges the announcement" "d2/5" "$L2"
quiet "Y5"

# ULTRA: A PLAN WITH NO FIVE-HOUR WINDOW AT ALL (2026-12-14, see the ULTRA comment in
# statusline.sh). Readings with no five-hour block are ordered by the model response that
# produced them (`resp_ts`); a reading WITH a block - live or past - keeps the 1.4.20 path.
ultra_payload() {   # $1 transcript, $2 weekly percentage
    printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","rate_limits":{"seven_day":{"used_percentage":%s,"resets_at":%s}}}' "$1" "$2" $((NOW + 302400))
}
iso_ago() { py "import datetime;print((datetime.datetime.now(datetime.timezone.utc)-datetime.timedelta(seconds=$1)).strftime('%Y-%m-%dT%H:%M:%S.000Z'))"; }
ep_ago()  { printf '%s' $(( $(date +%s) - $1 )); }
origin_of() { sed -E 's/.*"origin_ts":([0-9]+).*/\1/' "$1/.claude/quota-origin"; }
# UL1: the measured switch. The shared file still holds the Max 5x reading (93%, a five-hour
# deadline hours away, written ten minutes ago); the first Ultra response reads 0%.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"9","seven_day_used_pct":"93","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"max"}\n' \
    $((NOW - 600)) $((NOW + 16000)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"93","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 600)) > "$h/.claude/quota-origin"
trB="$h/b.jsonl"; transcript_dated 30 "$trB"
render_at 200 "$h" "$(ultra_payload "$trB" 0)"
grep -q '"five_hour_used_pct":"","seven_day_used_pct":"0","five_hour_resets_at":""' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL1  the first Ultra reading is published, five-hour fields EMPTY" "0, empty five-hour" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
grep -q '"resp_ts":[0-9]' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL1  and carries the response it came from" "resp_ts" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
grep -q '^week_used_pct=0$' "$h/.claude/quota-state" 2>/dev/null && ok \
    || bad "UL1  and quota-state carries it" "week_used_pct=0" "$(cat "$h/.claude/quota-state" 2>/dev/null)"
o=$(origin_of "$h")
[ "$o" -ge $((NOW - 60)) ] 2>/dev/null && ok \
    || bad "UL1  and the drop 93 -> 0 is a restart: the week starts at that response" "origin >= $((NOW - 60))" "$o"
quiet "UL1"
# UL2: a second session whose last response came BEFORE the restart (five minutes ago, 93%)
# does not hand the file back, nor make the next 0% read as a second restart.
trA="$h/a.jsonl"; transcript_dated 300 "$trA"
render_at 200 "$h" "$(ultra_payload "$trA" 93)"
grep -q '"seven_day_used_pct":"0"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL2  a pre-restart response does not hand 93% back" "0 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
render_at 200 "$h" "$(ultra_payload "$trB" 0)"
equals "UL2  and the restart is not detected a second time" "$o" "$(origin_of "$h")"
quiet "UL2"
# UL3: a newer response that reads HIGHER (consumption rising) replaces it; the origin stays.
printf '{"type":"assistant","timestamp":"%s"}\n' "$(iso_ago 5)" > "$trB"
render_at 200 "$h" "$(ultra_payload "$trB" 2)"
grep -q '"seven_day_used_pct":"2"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL3  the next Ultra reading replaces it" "2 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
equals "UL3  and the restart is not moved" "$o" "$(origin_of "$h")"
quiet "UL3"
# UL4: an IDLE account. The same reading, its response 30 minutes old, re-publishes itself, so
# quota-state stays fresh for the spend guard - as a Max session with a live window does.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
r=$(ep_ago 1800)
tr="$h/t.jsonl"
printf '{"type":"assistant","timestamp":"%s"}\n' "$(py "import datetime;print(datetime.datetime.fromtimestamp($r,datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.250Z'))")" > "$tr"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"4","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"s","resp_ts":%s250}\n' \
    $((NOW - 600)) $((NOW + 302400)) "$r" > "$h/.claude/rate-limits.json"
render_at 200 "$h" "$(ultra_payload "$tr" 4)"
qs_ts=$(sed -n 's/^ts=//p' "$h/.claude/quota-state" 2>/dev/null)
[ "${qs_ts:-0}" -ge $((NOW - 5)) ] 2>/dev/null && ok \
    || bad "UL4  an idle Ultra session keeps quota-state fresh" "ts >= $((NOW - 5))" "${qs_ts:-absent}"
quiet "UL4"
# UL5: ...but not past five hours, and never displacing a file it cannot order.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
tr="$h/t.jsonl"; transcript_dated 1800 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 4)"
[ -e "$h/.claude/rate-limits.json" ] && bad "UL5  a 30-minute-old response is not the first publisher" "absent" "$(cat "$h/.claude/rate-limits.json")" || ok
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
r=$(ep_ago 19000)
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"4","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"s","resp_ts":%s}\n' \
    $((NOW - 600)) $((NOW + 302400)) "$r" > "$h/.claude/rate-limits.json"
tr="$h/t.jsonl"; transcript_dated 19000 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 4)"
[ -e "$h/.claude/quota-state" ] && bad "UL5  nor does a response over five hours old refresh anything" "no quota-state" "$(cat "$h/.claude/quota-state")" || ok
quiet "UL5"
# UL6: MAX, the response that landed just before its own window closed (no block, 60 s old),
# while another Max session keeps the shared file current with a live window (written 5 s
# ago): its 7% must not lower 22%, nor move the week (Codex review 2026-12-14, variant 2).
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"9","seven_day_used_pct":"22","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"live"}\n' \
    $((NOW - 5)) $((NOW + 16000)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"22","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 5)) > "$h/.claude/quota-origin"
ob=$(origin_of "$h")
tr="$h/t.jsonl"; transcript_dated 60 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
grep -q '"seven_day_used_pct":"22"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL6  a Max response older than a live writer does not lower 22%" "22 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
equals "UL6  and does not move the week" "$ob" "$(origin_of "$h")"
quiet "UL6"
# UL7: MAX, the same with the five-hour block PRESENT but already past (Codex review
# 2026-12-14, the main fixture): the 1.4.20 path - nothing lowered, nothing moved.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"9","seven_day_used_pct":"22","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"other"}\n' \
    $((NOW - 10)) $((NOW + 18000)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"22","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 10)) > "$h/.claude/quota-origin"
ob=$(origin_of "$h")
tr="$h/t.jsonl"; transcript_dated 60 "$tr"
P=$(printf '{"workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"},"transcript_path":"%s","rate_limits":{"five_hour":{"used_percentage":40,"resets_at":%s},"seven_day":{"used_percentage":7,"resets_at":%s}}}' "$tr" $((NOW - 30)) $((NOW + 302400)))
render_at 200 "$h" "$P"
grep -q '"seven_day_used_pct":"22"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL7  a past five-hour block keeps the 1.4.20 path: 22% stays" "22 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
equals "UL7  and the week is not moved" "$ob" "$(origin_of "$h")"
[ -e "$h/.claude/quota-state" ] && bad "UL7  and no quota-state is written" "absent" "$(cat "$h/.claude/quota-state")" || ok
quiet "UL7"
# UL8: a "<synthetic>" assistant entry (written on an interrupt) 30 s old after a real response
# 19 hours old is no response: its old 7% does not lower 22% nor move the week.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"22","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"live"}\n' \
    $((NOW - 60)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"22","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 60)) > "$h/.claude/quota-origin"
ob=$(origin_of "$h")
tr="$h/t.jsonl"
printf '{"type":"assistant","timestamp":"%s","message":{"model":"claude-opus-5-5"}}\n{"type":"assistant","timestamp":"%s","message":{"model":"<synthetic>"}}\n' "$(iso_ago 68400)" "$(iso_ago 30)" > "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
grep -q '"seven_day_used_pct":"22"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL8  a synthetic entry is no response: 22% stays" "22 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
equals "UL8  and the week is not moved" "$ob" "$(origin_of "$h")"
quiet "UL8"
# UL9: publication OFF, two sessions either side of a restart: quota-origin is ordered by
# response too, so the older one cannot rewrite `seen_pct` high and fake a second restart.
h=$(new_home)
conf "$h" "PUBLISH_STATE=no"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"93","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 600)) > "$h/.claude/quota-origin"
trB="$h/b.jsonl"; transcript_dated 20 "$trB"
render_at 200 "$h" "$(ultra_payload "$trB" 0)"
o=$(origin_of "$h")
[ "$o" -ge $((NOW - 60)) ] 2>/dev/null && ok || bad "UL9  publication off: the restart is still seen" "origin >= $((NOW - 60))" "$o"
trA="$h/a.jsonl"; transcript_dated 300 "$trA"
render_at 200 "$h" "$(ultra_payload "$trA" 93)"
grep -q '"seen_pct":"0"' "$h/.claude/quota-origin" && ok \
    || bad "UL9  and a pre-restart response does not rewrite seen_pct" "seen_pct 0" "$(cat "$h/.claude/quota-origin")"
quiet "UL9"
# UL10: two responses in the SAME second, either side of a restart (Codex review 2026-12-14,
# round 2): the milliseconds order them, so the earlier 93% cannot hand the file back.
iso_ms() { py "import datetime;b=datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)-datetime.timedelta(seconds=30);print((b+datetime.timedelta(milliseconds=$1)).strftime('%Y-%m-%dT%H:%M:%S.')+'%03d'%$1+'Z')"; }
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"9","seven_day_used_pct":"93","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"max"}\n' \
    $((NOW - 600)) $((NOW + 16000)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"93","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 600)) > "$h/.claude/quota-origin"
trA="$h/a.jsonl"; printf '{"type":"assistant","timestamp":"%s"}\n' "$(iso_ms 100)" > "$trA"
trB="$h/b.jsonl"; printf '{"type":"assistant","timestamp":"%s"}\n' "$(iso_ms 900)" > "$trB"
render_at 200 "$h" "$(ultra_payload "$trB" 0)"
o=$(origin_of "$h")
render_at 200 "$h" "$(ultra_payload "$trA" 93)"
grep -q '"seven_day_used_pct":"0"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL10 an earlier response in the same second does not hand 93% back" "0 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
render_at 200 "$h" "$(ultra_payload "$trB" 0)"
equals "UL10 and the restart is not detected a second time" "$o" "$(origin_of "$h")"
quiet "UL10"
# UL11: a `tie` reading (response 30 min old) re-publishes only itself: a DIFFERENT reading
# newer than the one on disk does not replace it, nor date a restart now (round 2).
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"93","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"s","resp_ts":%s000}\n' \
    $((NOW - 600)) $((NOW + 302400)) "$(ep_ago 2400)" > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"93","stamp":%s,"resp_ts":%s000}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 600)) "$(ep_ago 2400)" > "$h/.claude/quota-origin"
ob=$(origin_of "$h")
tr="$h/t.jsonl"; transcript_dated 1800 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 0)"
grep -q '"seven_day_used_pct":"93"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL11 a different 30-minute-old reading does not replace the file" "93 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
equals "UL11 and does not date a restart now" "$ob" "$(origin_of "$h")"
quiet "UL11"
# UL13: the shared file is a Max reading from twelve hours before (81%, its five-hour window
# long closed, no response to order by); the first Ultra response, 30 s old, reads 58%. The
# response is younger than the file: the lower reading is the newer truth and is published,
# whatever it lands on.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"76","seven_day_used_pct":"81","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"max"}\n' \
    $((NOW - 45000)) $((NOW - 44999)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"81","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) $((NOW - 45000)) > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 58)"
grep -q '"seven_day_used_pct":"58"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL13 a response younger than the file lowers it, restart-shaped or not" "58 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
grep -q '^week_used_pct=58' "$h/.claude/quota-state" 2>/dev/null && ok \
    || bad "UL13 and quota-state carries it" "week_used_pct=58" "$(cat "$h/.claude/quota-state" 2>/dev/null)"
quiet "UL13"
# UL13b: the same file written AFTER our response (stamp 10 s ago, response 30 s ago): the
# file may hold the newer reading, and a drop that is not restart-shaped is refused as before.
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"76","seven_day_used_pct":"81","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"max"}\n' \
    "$(ep_ago 10)" $((NOW - 44999)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 58)"
grep -q '"seven_day_used_pct":"81"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL13b a file written after our response is not lowered without a restart" "81 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
quiet "UL13b"
# UL14: as UL13, but quota-origin was written from a response NEWER than ours (a restart seen
# while publication was off): ours is from before it, and the old file is not lowered by it
# (Codex review 2026-12-14).
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"76","seven_day_used_pct":"81","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"max"}\n' \
    $((NOW - 45000)) $((NOW - 44999)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"0","stamp":%s,"resp_ts":%s}\n' \
    $((NOW - 20)) $((NOW + 302400)) $((NOW - 20)) "$(( $(ep_ago 10) * 1000 ))" > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 58)"
grep -q '"seven_day_used_pct":"81"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL14 a response older than quota-origin's does not lower the file" "81 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
quiet "UL14"
# UL14b: the same with a restart-shaped drop (81 -> 8): quota-origin, dated from a newer
# response, still wins (Codex bounded round 2026-12-14).
h=$(new_home)
conf "$h" "PUBLISH_STATE=yes"
printf '{"stamp":%s,"five_hour_used_pct":"76","seven_day_used_pct":"81","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"max"}\n' \
    $((NOW - 45000)) $((NOW - 44999)) $((NOW + 302400)) > "$h/.claude/rate-limits.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"0","stamp":%s,"resp_ts":%s}\n' \
    $((NOW - 20)) $((NOW + 302400)) $((NOW - 20)) "$(( $(ep_ago 10) * 1000 ))" > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 8)"
grep -q '"seven_day_used_pct":"81"' "$h/.claude/rate-limits.json" 2>/dev/null && ok \
    || bad "UL14b a restart-shaped drop older than quota-origin's response is not published" "81 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json" 2>/dev/null)"
quiet "UL14b"

# ============================================================ THE WEEKLY BAR (no five-hour window)
# Ema, 2026-12-14: on Ultra there is only the week, and he wants to see it - a bar of twenty
# cells with a vertical mark where a constant pace would be now. Max (a five-hour block) keeps
# the 1.4.20 line, figure for figure.
section "The weekly bar and the estimated fraction (no five-hour window)"
wb_home() {   # $1 origin age in seconds (the window span is origin age + 302400)
    local h; h=$(new_home)
    conf "$h" "PUBLISH_STATE=yes"
    printf '{"oauthAccount":{"organizationRateLimitTier":"default_claude_max_20x","planDisplayName":"Ultra"}}\n' > "$h/.claude.json"
    printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"%s","stamp":%s}\n' \
        $((NOW - $1)) $((NOW + 302400)) "${2:-20}" $((NOW - 60)) > "$h/.claude/quota-origin"
    printf '%s' "$h"
}
wb_raw() {    # the raw line, colours kept: $1 home, $2 payload, $3 columns
    printf '%s' "$2" > "$1/in.json"
    HOME="$1" TMPDIR="$1/tmp/" CC_STATUSLINE_LANG=en COLUMNS="$3" bash "$SL" < "$1/in.json" 2>/dev/null
}
# WB1: half the week gone (origin 3.5 days ago), 20% used: four full cells, the mark on cell 11.
h=$(wb_home 302400); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 20)"
has "WB1 the bar: four cells of 20%, the mark at half the week" "7d ████░░░░░░│░░░░░░░░░ d4/7" "$L2"
quiet "WB1"
# WB2: the same week on Max (a five-hour block): no bar at all.
h=$(wb_home 302400); printf '{"organizationRateLimitTier":"default_claude_max_5x"}\n' > "$h/.claude.json"
render_at 200 "$h" "$(payload 10 20 $((NOW + 7000)) $((NOW + 302400)))"
hasnt "WB2 with a five-hour block there is no bar" "░" "$L2"
hasnt "WB2b nor a bar cell"                         "█" "$L2"
# WB3: the fill takes the colour of the pace bracket, band for band (half the week gone).
h=$(wb_home 302400); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
raw=$(wb_raw "$h" "$(ultra_payload "$tr" 45)" 200)
has "WB3 five points under the pace: green fill" $'\033[38;2;0;200;0m█████████' "$raw"
h=$(wb_home 302400); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
raw=$(wb_raw "$h" "$(ultra_payload "$tr" 51.5)" 200)
has "WB3a a point and a half over (+2.5h, green bracket): green fill" $'\033[38;2;0;200;0m██████████' "$raw"
h=$(wb_home 302400 50); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
raw=$(wb_raw "$h" "$(ultra_payload "$tr" 58)" 200)
has "WB3b eight points over (+13h, amber bracket): amber fill" $'\033[38;2;255;165;0m██████████' "$raw"
h=$(wb_home 302400 60); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
raw=$(wb_raw "$h" "$(ultra_payload "$tr" 70)" 200)
has "WB3c twenty points over (+1d 10h, red bracket): red fill" $'\033[38;2;230;60;60m██████████' "$raw"
# WB4: eighths. 21% is 33.6 eighths: four cells and a partial of two eighths.
h=$(wb_home 302400); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 21.2)"
has "WB4 a partial cell in eighths" "7d ████▎░░░░░│" "$L2"
# WB5: a narrow terminal loses the share, then the bar, and keeps the pace bracket.
h=$(wb_home 302400); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 90 "$h" "$(ultra_payload "$tr" 20)"
hasnt "WB5 at 90 columns the bar goes"            "░" "$L2"
has   "WB5b and the pace bracket stays on the block" "(today still" "$L2"
matches "WB5c with the pace on the same line" '\(\-[0-9,.]+% \| \-' "$L2"
h=$(wb_home 302400); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
render_at 130 "$h" "$(ultra_payload "$tr" 20)"
has     "WB5d at 130 columns the bar stays"       "░" "$L2"
matches "WB5e next to the pace bracket" '\(\-[0-9,.]+% \| \-' "$L2"

# --- THE ESTIMATED FRACTION OF A POINT ---
wb_log() {    # $1 home, then pairs "age:percent"
    local h=$1 key a p; shift
    key=$(date -r $((NOW + 302400)) '+%Y-%m-%dT%H:%M%z')
    for e in "$@"; do a=${e%%:*}; p=${e#*:}
        printf '%s host=t plan=Ultra week=%s%% week_resets=%s five=-%% five_resets=- session=s\n' \
            "$(date -r $(( $(date +%s) - a )) '+%Y-%m-%dT%H:%M:%S%z')" "$p" "$key" >> "$h/.claude/quota-readings.log"
    done
}
# FE1: a point every 30 minutes, the current one 28 minutes old: 0.94 of a point, capped at 0.9.
h=$(wb_home 302400 7); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
wb_log "$h" 5300:5 3500:6 1700:7
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
has "FE1 an estimated figure, marked" "left ~92%" "$L2"
grep -q '^week_used_pct=7$' "$h/.claude/quota-state" 2>/dev/null && ok \
    || bad "FE1b quota-state keeps the measured point" "week_used_pct=7" "$(cat "$h/.claude/quota-state" 2>/dev/null)"
grep -q '^week_used_est=7.9$' "$h/.claude/quota-state" 2>/dev/null && ok \
    || bad "FE1c and carries the estimate beside it" "week_used_est=7.9" "$(cat "$h/.claude/quota-state" 2>/dev/null)"
grep -q 'week=7%' "$h/.claude/quota-readings.log" && ! grep -q 'week=7\.' "$h/.claude/quota-readings.log" && ok \
    || bad "FE1d the readings log records the server figure, never the estimate" "week=7%" "$(tail -2 "$h/.claude/quota-readings.log")"
quiet "FE1"
# FE2: a point every hour, the current one 18 minutes old: 0.3 of a point.
h=$(wb_home 302400 7); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
wb_log "$h" 8280:5 4680:6 1080:7
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
has "FE2 three tenths of a point after three tenths of the step" "left ~93%" "$L2"
grep -q '^week_used_est=7.3$' "$h/.claude/quota-state" 2>/dev/null && ok \
    || bad "FE2b the fraction is the share of the step elapsed" "week_used_est=7.3" "$(cat "$h/.claude/quota-state" 2>/dev/null)"
# FE3: one step only - no pace to read, no estimate.
h=$(wb_home 302400 7); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
wb_log "$h" 3600:6 1800:7
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
hasnt "FE3 one step is no pace: no estimate" "~" "$L2"
# FE4: the log is ahead of this reading (an older session redrawing): no estimate.
h=$(wb_home 302400 7); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
wb_log "$h" 7200:5 5400:6 3600:7 600:8
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
hasnt "FE4 a log ahead of the reading: no estimate" "~" "$L2"
# FE5: the current point is seven hours old, the steps before it 2h apart: the pace stopped.
h=$(wb_home 302400 7); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
wb_log "$h" 40000:5 30000:6 25000:7
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
hasnt "FE5 a step long overdue: no estimate" "~" "$L2"
# FE7: a point every 30 minutes, the current one 90 minutes old (a pause): no estimate.
h=$(wb_home 302400 7); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
wb_log "$h" 9000:5 7200:6 5400:7
render_at 200 "$h" "$(ultra_payload "$tr" 7)"
hasnt "FE7 after a pause of three steps: no estimate" "~" "$L2"
# FE6: on Max, the same log changes nothing.
h=$(wb_home 302400 7); printf '{"organizationRateLimitTier":"default_claude_max_5x"}\n' > "$h/.claude.json"
wb_log "$h" 7200:5 5400:6 3600:7
render_at 200 "$h" "$(payload 10 7 $((NOW + 7000)) $((NOW + 302400)))"
hasnt "FE6 with a five-hour block there is no estimate" "~" "$L2"

# --- A RESTART WITH NO FIVE-HOUR WINDOW IS DATED AT ITS RESPONSE ---
# OR1: the counter read 81% an hour ago; a response five minutes old reads 2%: the restart
# is dated at the response, not at this redraw.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
printf '{"oauthAccount":{"organizationRateLimitTier":"default_claude_max_20x","planDisplayName":"Ultra"}}\n' > "$h/.claude.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"81","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) "$(ep_ago 3600)" > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 300 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 2)"
o=$(origin_of "$h"); r=$(ep_ago 300)
[ $(( o - r )) -ge -2 ] && [ $(( o - r )) -le 2 ] && ok \
    || bad "OR1 a restart is dated at the response that read it" "origin ~$r" "$o"
quiet "OR1"
# SH1: an idle session (last response 20 hours ago, 58%) and a shared reading from a response
# a minute old (9%, same weekly deadline): the idle session draws 9%.
h=$(wb_home 302400 9); tr="$h/t.jsonl"; transcript_dated 72000 "$tr"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"9","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"live","resp_ts":%s000}\n' \
    "$(ep_ago 60)" $((NOW + 302400)) "$(ep_ago 60)" > "$h/.claude/rate-limits.json"
render_at 200 "$h" "$(ultra_payload "$tr" 58)"
has "SH1 an idle session draws the newer shared weekly reading" "left 91%" "$L2"
grep -q '"seven_day_used_pct":"9"' "$h/.claude/rate-limits.json" && ok \
    || bad "SH1b and does not overwrite it" "9 in rate-limits.json" "$(cat "$h/.claude/rate-limits.json")"
quiet "SH1"
# SH2: the shared reading is OLDER than this session's response: this session's own figure.
h=$(wb_home 302400 9); tr="$h/t.jsonl"; transcript_dated 30 "$tr"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"9","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"old","resp_ts":%s000}\n' \
    "$(ep_ago 600)" $((NOW + 302400)) "$(ep_ago 600)" > "$h/.claude/rate-limits.json"
render_at 200 "$h" "$(ultra_payload "$tr" 12)"
has "SH2 a fresher own response keeps its own figure" "left 88%" "$L2"
# SH3: a shared reading of ANOTHER week is not adopted.
h=$(wb_home 302400 9); tr="$h/t.jsonl"; transcript_dated 72000 "$tr"
printf '{"stamp":%s,"five_hour_used_pct":"","seven_day_used_pct":"9","five_hour_resets_at":"","seven_day_resets_at":"%s","session_id":"live","resp_ts":%s000}\n' \
    "$(ep_ago 60)" $((NOW + 302400 + 604800)) "$(ep_ago 60)" > "$h/.claude/rate-limits.json"
render_at 200 "$h" "$(ultra_payload "$tr" 58)"
has "SH3 another week's reading is not adopted" "left 42%" "$L2"
# OR2: the same, but the previous record carries no stamp: the restart is dated at the redraw.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
printf '{"oauthAccount":{"organizationRateLimitTier":"default_claude_max_20x","planDisplayName":"Ultra"}}\n' > "$h/.claude.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"81"}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 300 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 2)"
o=$(origin_of "$h")
[ "$o" -ge $(( $(ep_ago 0) - 5 )) ] && ok \
    || bad "OR2 with no stamp to bound it, the restart is dated at the redraw" "origin ~now" "$o"
# OR3: a response twenty minutes old is not trusted to date it: the redraw does.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
printf '{"oauthAccount":{"organizationRateLimitTier":"default_claude_max_20x","planDisplayName":"Ultra"}}\n' > "$h/.claude.json"
printf '{"origin_ts":%s,"week_reset":%s,"seen_pct":"81","stamp":%s}\n' \
    $((NOW + 302400 - 604800)) $((NOW + 302400)) "$(ep_ago 3600)" > "$h/.claude/quota-origin"
tr="$h/t.jsonl"; transcript_dated 1200 "$tr"
render_at 200 "$h" "$(ultra_payload "$tr" 2)"
o=$(origin_of "$h")
r=$(ep_ago 1200)
[ $(( o - r )) -gt 5 ] || [ $(( r - o )) -gt 5 ] && ok \
    || bad "OR3 a response over ten minutes old does not date the restart" "origin not at $r" "$o"
# UL12: an announced restart (RESET_AT_RENEWAL) is confirmed by a no-block reading only from a
# response given AFTER the instant (round 2) - and still is, from one given after it.
for spec in "UL12|500|no" "UL12b|20|yes"; do
    id=${spec%%|*}; rest=${spec#*|}; age=${rest%%|*}; conf_ok=${rest#*|}
    h=$(new_home)
    conf "$h" "PUBLISH_STATE=yes
RENEWAL_TIME=$(at -300 %H:%M)
RESET_AT_RENEWAL=$(at -300 %Y-%m-%d)"
    tr="$h/t.jsonl"; transcript_dated "$age" "$tr"
    render_at 200 "$h" "$(ultra_payload "$tr" 4)"
    o=$(origin_of "$h")
    if [ "$conf_ok" = yes ]; then
        [ "$o" -gt $((NOW - 400)) ] 2>/dev/null && ok || bad "$id a response after the instant confirms it" "origin within the last 400 s" "$o"
    else
        equals "$id a response from before the instant confirms nothing" "$((NOW + 302400 - 604800))" "$o"
    fi
    quiet "$id"
done

# A date outside the current window, a malformed one, and no line at all: seven days.
for spec in "R10|$(at 864000 %Y-%m-%d)|outside the window" "R11|2026-1-5|malformed" "R12||absent"; do
    id=${spec%%|*}; rest=${spec#*|}; d=${rest%%|*}; why=${rest#*|}
    h=$(new_home)
    conf "$h" "PUBLISH_STATE=yes
RESET_AT_RENEWAL=$d"
    render_at 200 "$h" "$(payload 10 30 $((NOW + 7200)) $((NOW + 388800)))"
    has   "$id  a date $why changes nothing"                  "d3/7" "$L2"
    quiet "$id"
done

# ================================================== 5d. the seven languages
section "The labels in every language the script speaks"

# One payload, seven renders. Each language is checked on the three things that differ from
# English: the balance label, the day counter (a prefix in Europe, a suffix in Japanese and
# Chinese) and the decimal separator.
h=$(new_home); conf "$h" "PUBLISH_STATE=no"
P=$(payload 10 40 $((NOW + 7200)) $((NOW + 345600)))
for spec in \
    "it|oggi ancora 17,1% su 14,3%|g4/7" \
    "en|today still 17.1% of 14.3%|d4/7" \
    "fr|auj. encore 17,1% sur 14,3%|j4/7" \
    "de|heute noch 17,1% von 14,3%|T4/7" \
    "es|hoy aún 17,1% de 14,3%|d4/7" \
    "ja|今日あと 17.1% / 14.3%|4日目/7" \
    "zh|今日尚余 17.1% / 14.3%|第4天/7"
do
    lang=${spec%%|*}; rest=${spec#*|}; label=${rest%%|*}; didx=${rest#*|}
    # Under BOTH character types: a UTF-8 one, and LC_ALL=C, where bash counts bytes. Claude
    # Code passes its own environment to the render, and a session started from a shell that
    # exports LC_ALL=C is a real one (measured 2026-11-15). Before 1.4.12 the Japanese line
    # 2 folded at 200 columns under C, and these cases passed or failed with whatever locale
    # the person running the suite happened to have.
    for loc in en_US.UTF-8 C; do
        LC_ALL=$loc COLUMNS=200 render_lang "$lang" "$h" "$P"
        has   "L-$lang-$loc  balance and yardstick"   "($label)" "$L2"
        has   "L-$lang-$loc  day counter"             " $didx " "$L2"
        quiet "L-$lang-$loc"
    done
done

# THE FOLD MEASURES COLUMNS, WHATEVER THE LOCALE. The full Italian line 2 is rendered wide,
# its true width is measured by Python (bar cells, `│` and accents are one column each), and
# the line is rendered again in a terminal exactly that wide, under LC_ALL=C: it must not
# fold. Counting bytes made it about 20 columns wider than it is.
h2=$(new_home); conf "$h2" "PUBLISH_STATE=no"
COLUMNS=400 render_lang it "$h2" "$P"; it_n=$NLINES
it_w=$(printf '%s' "$OUT" | python3 -c 'import sys; print(max(len(l) for l in sys.stdin.read().split("\n")))')
LC_ALL=C COLUMNS=$it_w render_lang it "$h2" "$P"
equals "L-it-C1 a terminal exactly as wide as the line does not fold it" "$it_n" "$NLINES"
LC_ALL=C COLUMNS=$((it_w - 1)) render_lang it "$h2" "$P"
[ "$NLINES" -gt "$it_n" ] && ok || bad "L-it-C2 one column less does" "more than $it_n lines" "$NLINES"

# WIDE GLYPHS ARE TWO COLUMNS. A Japanese line has fewer characters than columns, and a
# fold that counts characters lets it overrun the edge - where Claude Code cuts it. The
# oracle here is Python's east-asian-width table, not the script's own count: the terminal
# is asked for exactly as many columns as the line has CHARACTERS, and it has to fold.
COLUMNS=200 render_lang ja "$h" "$P"
# Characters counted by Python, not `${#}`: under LC_ALL=C the shell running this suite counts
# bytes, and the oracle would then measure the locale instead of the line.
ja_chars=$(printf '%s' "$L2" | python3 -c 'import sys; print(len(sys.stdin.read()))')
ja_cols=$(printf '%s' "$L2" | python3 -c 'import sys,unicodedata; s=sys.stdin.read(); print(sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s))')
[ "$ja_cols" -gt "$ja_chars" ] && ok || bad "L-ja-w1 the oracle sees wide glyphs" "columns > characters" "$ja_cols vs $ja_chars"
COLUMNS=$ja_chars render_lang ja "$h" "$P"
[ "$NLINES" -gt 2 ] && ok || bad "L-ja-w2 a width equal to the character count folds" "more than 2 lines" "$NLINES"

# The locale alone, with no override, picks the language; anything unknown is English.
for spec in "fr_FR.UTF-8|auj. encore" "de_DE.UTF-8|heute noch" "es_ES.UTF-8|hoy aún" \
            "ja_JP.UTF-8|今日あと" "zh_CN.UTF-8|今日尚余" "it_IT.UTF-8|oggi ancora" \
            "pt_BR.UTF-8|today still" "C|today still"
do
    loc=${spec%%|*}; label=${spec#*|}
    COLUMNS=200 LANG="$loc" LC_ALL="$loc" LC_MESSAGES="$loc" render_lang "" "$h" "$P"
    has "L-locale $loc" "$label" "$L2"
done

# LC_ALL=C NAMES NO LANGUAGE. A shell exporting it as a numeric-safety guard used to hide an
# Italian LANG behind it, and the whole line went English (measured 2026-10-12).
for v in C POSIX C.UTF-8; do
    COLUMNS=200 LANG="it_IT.UTF-8" LC_ALL="$v" LC_MESSAGES="" render_lang "" "$h" "$P"
    has "L-locale LC_ALL=$v leaves LANG to decide" "oggi ancora" "$L2"
done

# THE GITHUB MARK IS BYTES. U+F09B is a private-use glyph: invisible in a diff, invisible in a
# review, and lost by an editor that normalises what it cannot see - which is exactly how it
# went missing on 2026-09-03 and stayed missing for twelve days. So the assertion is on the
# three UTF-8 bytes, written in octal so that bash 3.2 can produce them, never on the look.
GH=$(printf '\357\202\233')
for host in github gitlab; do
    h=$(new_home); repo="$h/repo"; mkdir -p "$repo"
    git -C "$repo" init -q >/dev/null 2>&1
    git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x >/dev/null 2>&1
    git -C "$repo" remote add origin "https://$host.com/x/y.git"
    render "$h" "{\"workspace\":{\"current_dir\":\"$repo\"},\"model\":{\"display_name\":\"Opus 5\"},\"transcript_path\":\"\",\"context_window\":{\"used_percentage\":12}}"
    if [ "$host" = github ]; then
        has   "G1  a github origin shows the mark, byte for byte"   "$GH" "$L1"
    else
        hasnt "G2  any other host shows no repo mark at all"        "$GH" "$L1"
    fi
    quiet "G3-$host"
done

# THE EDGE, IN BOTH DIRECTIONS. 15% is the line: at or below it the counter is treated as
# having gone back to the start, above it the fall is the server correcting its own number.
# Testing one side only would pass just as happily with no threshold at all.
for probe in "15 shortens d1/2" "16 holds d6/7"; do
    set -- $probe
    landed=$1; expect=$3
    h=$(new_home); conf "$h" "PUBLISH_STATE=yes"
    WREset=$((NOW + 113000))
    render "$h" "$(payload 90 $((landed + 10)) $((NOW + 300)) "$WREset")"
    render "$h" "$(payload 3 "$landed" $((NOW + 17000)) "$WREset")"
    has "W10-$landed  landing at $landed% $2 the window" "$expect" "$L2"
done

# =============================================================== 6. installer
# ============================================== 9. the bmad-loop run's own line
# The run block used to ride at the END of line 2, after both quota windows and the
# renewal countdown. Three blocks and two separators come first, so in an ordinary
# terminal the one thing that changes minute by minute was the part that got wrapped
# or cut. It now has line 3 to itself - but only when a run exists, because a row
# spent on nothing is a row taken from the terminal for ever.
section "The bmad-loop run has a line to itself"

US=$(printf '\037')

# Plants a run in the block's own cache, so no bmad-loop and no python is consulted:
# the payload under test is exactly the one written here. $1 home, $2 payload.
plant_run() {
    local h="$1" key cdir
    cp "$REPO/statusline-bmad.py" "$h/.claude/statusline-bmad.py"
    mkdir -p "$h/bin"
    printf '#!/bin/sh\nexit 0\n' > "$h/bin/bmad-loop"; chmod +x "$h/bin/bmad-loop"
    key=$(printf '%s' /tmp | cksum | cut -d' ' -f1)
    cdir="$(cache_dir_of "$h")"
    mkdir -p "$cdir"
    { printf '%s\n' "$(( $(date +%s) + 300 ))"; printf '%s\n' "$2"; } > "$cdir/bmad-$key"
}

h=$(new_home)
plant_run "$h" "running${US}7-4${US}dev${US}2820${US}${US}0${US}0"
_pk_path=$PATH; PATH="$h/bin:$PATH"
render "$h" "$(payload 22.5 41.2)"
PATH=$_pk_path
has    "B1  a live run lands on line 3"            "bmad 7-4" "$L3"
has    "B2  with its phase and elapsed time"       "47m (dev)" "$L3"
hasnt  "B3  and line 2 no longer carries it"       "bmad"     "$L2"
has    "B4  line 2 still carries the quota windows" "7d"       "$L2"
equals "B5  three lines in all"                    "3"        "$NLINES"
quiet  "B6"

# A paused run says why and where, still on its own line.
h=$(new_home)
plant_run "$h" "paused${US}7-4${US}review${US}600${US}budget${US}0${US}2"
_pk_path=$PATH; PATH="$h/bin:$PATH"
render "$h" "$(payload 22.5 41.2)"
PATH=$_pk_path
has    "B7  a paused run keeps its reason on line 3" "budget"  "$L3"
hasnt  "B8  and still nothing on line 2"             "bmad"    "$L2"

# An age the helper could not establish must cost the DURATION, not the block, and
# above all it must not be drawn as "0m": zero is a plausible number, so it reads as a
# measurement and stops anybody from looking.
h=$(new_home)
plant_run "$h" "running${US}7-4${US}dev${US}${US}${US}0${US}0"
_pk_path=$PATH; PATH="$h/bin:$PATH"
render "$h" "$(payload 22.5 41.2)"
PATH=$_pk_path
hasnt  "B10 no age: nothing that looks like a duration" "0m"     "$L3"
has    "B11 but the run, and what it is doing, remain"  "7-4"    "$L3"
has    "B11b including the phase"                       "(dev)"  "$L3"

# --- the helper itself, where the age is actually computed ---
# bmad-loop writes `started_at` as plain wall-clock with no offset. Reading it as UTC
# shifted every run by the machine's offset: measured in CEST, a 42-minute-old run came
# out at MINUS 78 minutes, which the shell clamped to "0m" for the first two hours of
# every run. The test lives here, against a planted bmad-loop, because that is where the
# arithmetic is.
OFFSET=$(py "import datetime;print(int(datetime.datetime.now().astimezone().utcoffset().total_seconds()))")
if [ "$OFFSET" = "0" ]; then
    skip "B12 a naive started_at is local time, not UTC" "this machine runs at UTC, the two readings coincide"
else
    hb=$(new_home); mkdir -p "$hb/bin"
    STARTED=$(py "import datetime;print((datetime.datetime.now()-datetime.timedelta(minutes=42)).strftime('%Y-%m-%dT%H:%M:%S'))")
    cat > "$hb/bin/bmad-loop" <<FAKE
#!/bin/sh
case "\$2" in
  --json) case "\$1" in
      list)   printf '{"schema_version":1,"runs":[{"ref":"ab12","run_id":"r1","run_type":"story","started_at":"$STARTED","status":"running","paused_stage":""}]}' ;;
      status) printf '{"tasks":[{"story_key":"7-4","phase":"dev"}]}' ;;
  esac ;;
esac
FAKE
    chmod +x "$hb/bin/bmad-loop"
    AGE=$(PATH="$hb/bin:$PATH" python3 "$REPO/statusline-bmad.py" /tmp | cut -d"$US" -f4)
    if [ -n "$AGE" ] && [ "$AGE" -gt 2400 ] 2>/dev/null && [ "$AGE" -lt 2700 ] 2>/dev/null; then ok
    else bad "B12 a naive started_at is local time, not UTC" "about 2520s for a 42-minute-old run" "${AGE:-<empty>}"; fi
fi

# A PAUSED RUN SOMEBODY HAS TAKEN IN HAND is not idle. The supervisor writes a card,
# `.bmad-loop/supervisor/<run>/manual.json`, and the line says MANUAL FIX with the card's step
# instead of the pause reason (Ema, 2026-09-22: «non è vero che è in pausa ferma»).
h=$(new_home)
plant_run "$h" "manual${US}7-4${US}${US}600${US}3/8 patch applied · dm20${US}0${US}0"
_pk_path=$PATH; PATH="$h/bin:$PATH"
render "$h" "$(payload 22.5 41.2)"
PATH=$_pk_path
has    "B13 a run taken in hand says so"                "MANUAL FIX: 3/8 patch applied · dm20" "$L3"
hasnt  "B14 and not that it is paused"                  "PAUSED" "$L3"
quiet  "B15"

# The helper reads the card. A stale card says "stalled", a card waiting on the reader says
# so instead - opposite states, one needs a rescue and the other needs YOU - and the words
# follow the language the status line passes in PK_UI_LANG.
hb=$(new_home); mkdir -p "$hb/bin" "$hb/proj/.bmad-loop/supervisor/r1"
STARTED=$(py "import datetime;print((datetime.datetime.now()-datetime.timedelta(minutes=42)).strftime('%Y-%m-%dT%H:%M:%S'))")
cat > "$hb/bin/bmad-loop" <<FAKE
#!/bin/sh
case "\$2" in
  --json) case "\$1" in
      list)   printf '{"schema_version":1,"runs":[{"ref":"ab12","run_id":"r1","run_type":"story","started_at":"$STARTED","status":"paused","paused_stage":"review"}]}' ;;
      status) printf '{"tasks":[{"story_key":"7-4","phase":"review"}]}' ;;
  esac ;;
esac
FAKE
chmod +x "$hb/bin/bmad-loop"
CARD="$hb/proj/.bmad-loop/supervisor/r1/manual.json"
OLD=$(( $(date +%s) - 7200 ))
helper() { PATH="$hb/bin:$PATH" PK_UI_LANG="$1" python3 "$REPO/statusline-bmad.py" "$hb/proj"; }
printf '{"owner":"dm20","since":%s,"updated":%s,"step":"3/8 patch applied","done":false}' "$OLD" "$OLD" > "$CARD"
has   "B16 the helper turns a carded pause into manual"   "manual${US}" "$(helper en)"
has   "B17 a card untouched for two hours is stalled"     "3/8 patch applied · dm20 (stalled 120m)" "$(helper en)"
has   "B18 in the language asked for"                     "(fermo da 120m)" "$(helper it)"
printf '{"owner":"dm20","since":%s,"updated":%s,"step":"3/8","waiting_for":"Ema","done":false}' "$OLD" "$OLD" > "$CARD"
has   "B19 a card waiting on the reader is not stalled"   "(waiting for YOU 120m)" "$(helper en)"
has   "B20 nor in Italian"                                "(aspetta TE da 120m)" "$(helper it)"
printf '{"owner":"dm20","since":%s,"step":"3/8","done":true}' "$OLD" > "$CARD"
has   "B21 a card marked done leaves the run paused"      "paused${US}" "$(helper en)"

# No run: the row must not be paid for. Two lines, exactly as before this change.
h=$(new_home)
render "$h" "$(payload 22.5 41.2)"
equals "B9  no run, no third line"                 "2"        "$NLINES"
equals "B10 and line 3 is empty"                   ""         "$L3"
quiet  "B11"

# ================== 9b. one five-hour reading, shared by every session
section "The five-hour reading is shared between sessions"

# The shared file as another session would have left it. $2 percentage, $3 reset stamp.
plant_shared() {
    printf '{"stamp":%s,"five_hour_used_pct":"%s","seven_day_used_pct":"5","five_hour_resets_at":"%s","seven_day_resets_at":"%s","session_id":"other"}\n' \
        "$(date +%s)" "$2" "$3" "$(( $(date +%s) + 300000 ))" > "$1/.claude/rate-limits.json"
}

# S1. THE CASE THIS EXISTS FOR: our own snapshot is stale (20% used) because this terminal
# has been idle, while a working session has already seen 55%. Same window, so consumption
# cannot have fallen: 55 is simply the more recent reading, and we show it.
h=$(new_home); _r5=$(( $(date +%s) + 7000 ))
plant_shared "$h" "55" "$_r5"
render "$h" "$(payload 20 41.2 "$_r5")"
has   "S1  an idle session adopts the fresher reading" "5h left 45%" "$L2"
hasnt "S1b and not its own stale one"                  "5h left 80%" "$L2"; quiet "S1"

# S2. A shared file from a DIFFERENT five-hour window says nothing about ours.
h=$(new_home); _r5=$(( $(date +%s) + 7000 ))
plant_shared "$h" "55" "$(( _r5 + 9999 ))"
render "$h" "$(payload 20 41.2 "$_r5")"
has "S2  another window is not ours to learn from" "5h left 80%" "$L2"

# S3. A LOWER shared reading is an OLDER one, never a refund: we keep ours.
h=$(new_home); _r5=$(( $(date +%s) + 7000 ))
plant_shared "$h" "10" "$_r5"
render "$h" "$(payload 60 41.2 "$_r5")"
has "S3  a lower shared reading never wins" "5h left 40%" "$L2"

# S4. The shared file is written by another process: a value, not a promise.
h=$(new_home); _r5=$(( $(date +%s) + 7000 ))
plant_shared "$h" "not-a-number" "$_r5"
render "$h" "$(payload 20 41.2 "$_r5")"
has "S4  a malformed shared value is dropped" "5h left 80%" "$L2"; quiet "S4"

# S5/S6 need PUBLISHING ON, and saying so out loud matters: with it off nothing is
# written at all, and S5 — which asserts the file did NOT change — would pass while
# testing nothing whatsoever. S6 is the case that caught exactly that.

# S5. 🔴 THE PUBLISHING HALF, and the one that stops the shared number BOUNCING: a session
# holding a LOWER five-hour reading must not overwrite a higher one in the same window.
# Before this, the weekly integer was the only tiebreak, sessions tied on it constantly,
# and the tie went to whoever redrew last — an idle terminal included.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"; _r5=$(( $(date +%s) + 7000 ))
plant_shared "$h" "55" "$_r5"
render "$h" "$(payload 20 5 "$_r5")"
_after=$(sed -n 's/.*"five_hour_used_pct":"\([^"]*\)".*/\1/p' "$h/.claude/rate-limits.json")
equals "S5  a staler session does not overwrite the shared file" "55" "$_after"

# S6. The mirror: a session that HAS seen more does publish it, or the file would freeze
# at the first value anybody ever wrote.
h=$(new_home); conf "$h" "PUBLISH_STATE=yes"; _r5=$(( $(date +%s) + 7000 ))
plant_shared "$h" "20" "$_r5"
render "$h" "$(payload 61 5 "$_r5")"
_after=$(sed -n 's/.*"five_hour_used_pct":"\([^"]*\)".*/\1/p' "$h/.claude/rate-limits.json")
equals "S6  a fresher session does publish" "61" "$_after"

# ================================ 10. updates available for bmad-loop / BMAD Method
section "Updates available: shown only when there IS one"

# The two halves are planted separately, exactly as they are read: what is PUBLISHED goes
# into the fetched file, what is INSTALLED into the places the status line reads live.
# No network is touched here, and none should ever be: a test that needs the internet
# fails for reasons that have nothing to do with the code, and then gets switched off.
plant_versions() {  # $1 home, $2 loop_installed, $3 loop_latest, $4 method_latest, $5 method_next, [$6 age_s], [$7 loop_releases], [$8 method_releases]
    { printf 'stamp=%s\n' "$(( $(date +%s) - ${6:-0} ))"
      printf 'loop_latest=%s\n' "$3"
      printf 'loop_installed=%s\n' "$2"
      printf 'method_latest=%s\n' "$4"
      printf 'method_next=%s\n' "$5"
      [ -n "${7:-}" ] && printf 'loop_releases=%s\n' "$7"
      [ -n "${8:-}" ] && printf 'method_releases=%s\n' "$8"; } > "$1/.claude/bmad-versions"
}
# A FAKE fetcher: it touches the network never, and leaves one file behind saying it ran.
# The real one is not usable in a test — it dials out — and a test that needs the internet
# fails for reasons that have nothing to do with the code, and then gets switched off.
# Wait for a file, up to $2 seconds, checking often. NEVER a fixed `sleep`: the fetch is
# spawned detached, so how long it takes to land is the machine's business, not ours. A
# fixed 0.3s wait made this suite report that macOS's system bash 3.2 does not spawn at
# all — measured five times in each shell afterwards, it spawns 5/5 in both. A flaky test
# that fails in the direction of "there is a defect" is worse than none: it was one step
# from being written up as a portability bug that does not exist.
wait_for() {  # $1 path, $2 seconds
    local i=0 n=$(( ${2:-3} * 10 ))
    while [ "$i" -lt "$n" ]; do
        [ -e "$1" ] && return 0
        sleep 0.1; i=$(( i + 1 ))
    done
    return 1
}

plant_fetcher() {  # $1 home
    printf '#!/bin/sh\ntouch "%s/FETCHED"\n' "$1" > "$1/.claude/bmad-versions.sh"
    chmod +x "$1/.claude/bmad-versions.sh"
}

# A project with BMAD Method installed at $3, and a payload whose cwd is $2 inside it.
plant_project() {  # $1 home, $2 subdir under the project root ("" for the root), $3 version
    local root="$1/proj"
    mkdir -p "$root/_bmad/_config"
    printf 'installation:\n  version: %s\n  installDate: x\nmodules:\n  - name: core\n    version: 9.9.9\n' "$3" \
        > "$root/_bmad/_config/manifest.yaml"
    [ -n "$2" ] && mkdir -p "$root/$2"
    printf '%s' "$root${2:+/$2}"
}
payload_in() {  # $1 dir, then the usual percentages
    local now; now=$(date +%s)
    printf '{"workspace":{"current_dir":"%s"},"model":{"display_name":"Opus 5"},"context_window":{"used_percentage":12},"rate_limits":{"five_hour":{"used_percentage":22.5,"resets_at":%s},"seven_day":{"used_percentage":41.2,"resets_at":%s}}}' \
        "$1" "$((now + 7000))" "$((now + 300000))"
}

# U1. THE WHOLE POINT: everything current, no run -> the line does not exist at all.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.12.0")
render "$h" "$(payload_in "$d")"
equals "U1  all current: still only two lines" "2" "$NLINES"
hasnt  "U1b and no arrow anywhere"             "⬆" "$OUT"; quiet "U1"

# U2. bmad-loop behind, no run: the line APPEARS, carrying only the update.
h=$(new_home); plant_versions "$h" "0.11.1" "0.12.0" "6.12.0" "6.11.1-next.44"
render "$h" "$(payload 22.5 41.2)"
has    "U2  bmad-loop behind: the tool is named"   "bmad-loop"  "$L3"
has    "U2b from the installed version to the new one" "0.11.1 → 0.12.0" "$L3"
hasnt  "U2c no release list cached: no count, no empty brackets" "(" "$L3"
equals "U2d the line exists without any run"       "3"          "$NLINES"; quiet "U2"

# U3. BMAD Method is per PROJECT: read from the manifest under the session's directory.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.11.0")
render "$h" "$(payload_in "$d")"
has    "U3  method behind: named with its target"  "→ 6.12.0" "$L3"
hasnt  "U3b and the loop, being current, is silent" "bmad-loop"           "$L3"; quiet "U3"

# U4. Both behind: both named, one line.
h=$(new_home); plant_versions "$h" "0.11.1" "0.12.0" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.11.0")
render "$h" "$(payload_in "$d")"
has    "U4  both: the loop"   "bmad-loop 0.11.1 → 0.12.0"   "$L3"
has    "U4b both: the method" "→ 6.12.0" "$L3"
equals "U4c still one line"   "3"                    "$NLINES"

# U5. With a run in flight the notice rides the SAME line, after the run.
h=$(new_home); plant_versions "$h" "0.11.1" "0.12.0" "6.12.0" "6.11.1-next.44"
plant_run "$h" "running${US}7-4${US}dev${US}2820${US}${US}0${US}0"
_pk_path=$PATH; PATH="$h/bin:$PATH"
render "$h" "$(payload 22.5 41.2)"
PATH=$_pk_path
has    "U5  the run is still there"        "bmad 7-4"           "$L3"
has    "U5b and the update joins it"       "bmad-loop 0.11.1 → 0.12.0" "$L3"
equals "U5c without costing a fourth line" "3"                  "$NLINES"

# U6. 🔴 THE CHANNEL — and this expectation was REVERSED on 2026-09-05, so the reason is
# written down rather than left as a number somebody adjusted. The original rule was "a
# hyphen means the `next` channel", and an adversarial review showed it false: bmad-method
# published its whole `6.0.0-Beta.*` series under `latest`. The rule now is that a
# prerelease install is offered whichever channel is genuinely newer, and the GREATER one
# when both are — so a project two minor versions behind the stable line hears about the
# stable line, instead of being kept inside a channel it was only guessed into.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.10.1-next.12")
render "$h" "$(payload_in "$d")"
has    'U6  a prerelease project is offered the greater of the two' "→ 6.12.0" "$L3"
hasnt  'U6b not the lesser one merely for sharing its channel' "→ 6.11.1-next.44" "$L3"

# U6c. When `next` really is ahead, a prerelease install is offered `next`.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.10.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.10.1-next.12")
render "$h" "$(payload_in "$d")"
has 'U6c and next when next is the greater' "→ 6.11.1-next.44" "$L3"

# U6d. 🔴 THE CASE THE OLD RULE GOT WRONG, with versions bmad-method actually published:
# installed `6.0.0-Beta.8`, stable `6.0.0` out, no `next` tag at all. The old rule saw a
# hyphen, looked only at an empty `next`, and said nothing — leaving the project on a beta
# for ever while its own final release sat there.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.0.0" ""
d=$(plant_project "$h" "" "6.0.0-Beta.8")
render "$h" "$(payload_in "$d")"
has 'U6d a beta is offered its own final release' "→ 6.0.0" "$L3"

# U6e. The direction that is never safe: a STABLE install is never nudged onto a
# prerelease, however much greater its number looks.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.13.0-next.1"
d=$(plant_project "$h" "" "6.12.0")
render "$h" "$(payload_in "$d")"
equals 'U6e a stable install is never offered a prerelease' "2" "$NLINES"

# U7. Installed AHEAD of what is published says nothing. Ema runs a fork of bmad-loop, so
# this is the ordinary case there, not a curiosity.
h=$(new_home); plant_versions "$h" "0.12.0" "0.11.1" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.12.0")
render "$h" "$(payload_in "$d")"
equals "U7  ahead of upstream: nothing to say" "2" "$NLINES"

# U8. No fetched file at all: silent, and no third line. The status line must never
# invent a target version, and must never wait for the network to find out.
h=$(new_home); d=$(plant_project "$h" "" "6.11.0")
render "$h" "$(payload_in "$d")"
equals "U8  nothing fetched yet: two lines" "2"  "$NLINES"
hasnt  "U8b and no empty brackets"          "()" "$OUT"; quiet "U8"

# U11. 🔴 A MACHINE WITH NO BMAD AT ALL IS LEFT ALONE. Not a nicety: without this gate the
# block walks directories on every redraw for somebody who has never heard of bmad, and —
# far worse in a published program — reaches the NETWORK every half hour for a tool that is
# not installed. PATH is cut down to the system directories so the author's own bmad-loop
# cannot make this case pass by accident.
# The file is planted DELIBERATELY STALE (a day old). With a fresh one the fetch would
# not happen anyway, and U11c below would pass while proving nothing: the only thing that
# may stop the dial-out here has to be the relevance gate itself.
h=$(new_home); plant_versions "$h" "0.11.1" "0.12.0" "6.12.0" "6.11.1-next.44" 86400
plant_fetcher "$h"
_pk_path=$PATH; PATH=/usr/bin:/bin
render "$h" "$(payload_in "/tmp")"
PATH=$_pk_path
equals "U11 no bmad anywhere: two lines"  "2"  "$NLINES"
hasnt  "U11b and nothing is announced"    "⬆"  "$OUT"
# 🔴 AND THE FETCHER WAS NOT EVEN REACHED FOR. Checking the drawn output alone would pass
# while the machine quietly dialled out every half hour for a tool it does not have — the
# output looks identical either way. So a fake fetcher is planted, the cached file is a
# day old so nothing ELSE could be holding the fetch back, and what is asserted is that it
# left no trace of having run.
# 🔴 It waits the FULL timeout, deliberately, and the same one the positive case below is
# allowed: a negative that checks sooner than the positive needs would pass by being early.
wait_for "$h/FETCHED" 3
hasnt "U11c and the fetcher was never reached for" "yes" "$( [ -e "$h/FETCHED" ] && echo yes )"; quiet "U11"

# U11d. The mirror, and without it the case above proves only that the fake never runs:
# ON A RELEVANT MACHINE with a stale cache, the fetcher IS reached for.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.11.1-next.44" 86400
plant_fetcher "$h"; d=$(plant_project "$h" "" "6.12.0")
_pk_path=$PATH; PATH=/usr/bin:/bin
render "$h" "$(payload_in "$d")"
PATH=$_pk_path
wait_for "$h/FETCHED" 3
has "U11d a relevant machine DOES refresh a stale cache" "yes" "$( [ -e "$h/FETCHED" ] && echo yes )"

# U12. The same machine, but sitting inside a BMAD project: now it IS relevant, and the
# per-project half must still work with no bmad-loop installed at all.
h=$(new_home); plant_versions "$h" "" "0.12.0" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.11.0")
_pk_path=$PATH; PATH=/usr/bin:/bin
render "$h" "$(payload_in "$d")"
PATH=$_pk_path
has   "U12 a project alone makes it relevant" "→ 6.12.0" "$L3"
hasnt "U12b and an uninstalled loop stays quiet" "bmad-loop" "$L3"

# U9. The manifest is found by walking UP: a session sitting three directories inside the
# project is still in that project.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "src/deep/deeper" "6.11.0")
render "$h" "$(payload_in "$d")"
has    "U9  found from three levels down" "→ 6.12.0" "$L3"

# U10. The version read is `installation.version`, NOT the per-module one that follows it.
# They are the same number today and are free to diverge tomorrow; the fixture makes the
# module version 9.9.9 precisely so reading the wrong one cannot look right.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" "6.11.1-next.44"
d=$(plant_project "$h" "" "6.11.0")
render "$h" "$(payload_in "$d")"
hasnt "U10 the module version is not what was read" "9.9.9" "$OUT"
has   "U10b the installation version was"           "→ 6.12.0" "$L3"


# ============================ 11. what an adversarial review found on 2026-09-05
section "The holes an adversarial review found"

# U13. A value out of the fetched file is PRINTED. A crafted one carrying an escape
# sequence would emit OSC 52 (clipboard write) on every redraw, eight times a minute.
h=$(new_home)
printf 'stamp=%s\nloop_latest=2.0.0\033]52;c;QUFBQQ\007\nloop_installed=1.0.0\nmethod_latest=6.12.0\nmethod_next=\n' \
    "$(date +%s)" > "$h/.claude/bmad-versions"
d=$(plant_project "$h" "" "6.12.0")
render "$h" "$(payload_in "$d")"
hasnt "U13 an escape sequence never reaches the terminal" "]52;" "$OUT"
hasnt "U13b nor does the value that carried it"           "2.0.0" "$OUT"; quiet "U13"

# U14. The walk was bounded at eight and failed SILENTLY past it: a project root nine
# levels above the session's directory was simply never found.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" ""
d=$(plant_project "$h" "a/b/c/d/e/f/g/h/i" "6.11.0")
render "$h" "$(payload_in "$d")"
has "U14 a project nine levels up is still found" "→ 6.12.0" "$L3"

# U15. A relative `current_dir` made `${d%/*}` return the same string for ever, so the walk
# tested one directory to exhaustion. It must simply produce nothing, quietly.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.0" ""
render "$h" "$(payload_in "src/deep")"
equals "U15 a relative path yields no notice, and no hang" "2" "$NLINES"; quiet "U15"

# U16. HOW FAR BEHIND: the final releases between the installed version and the target,
# counted from the list the fetcher caches. Prereleases are not in the list, so they never count.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "7.2.0" "" 0 "" "6.9.0,6.10.0,6.11.0,6.12.0,7.0.0,7.1.0,7.2.0"
d=$(plant_project "$h" "" "6.10.0")
render "$h" "$(payload_in "$d")"
has    "U16 installed, target and how many behind" "bmad-method 6.10.0 → 7.2.0 (5 behind)" "$L3"; quiet "U16"

h=$(new_home); plant_versions "$h" "0.11.1" "0.13.2" "6.12.0" "" 0 "0.13.2,0.13.1,0.13.0,0.12.0,0.11.1,0.11.0"
render "$h" "$(payload 22.5 41.2)"
has    "U16b the loop is counted the same way" "bmad-loop 0.11.1 → 0.13.2 (4 behind)" "$L3"; quiet "U16b"

h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "6.12.1" "" 0 "" "6.12.0,6.12.1"
d=$(plant_project "$h" "" "6.12.1-next.2")
render "$h" "$(payload_in "$d")"
has    "U16c a prerelease is one behind its own final release" "6.12.1-next.2 → 6.12.1 (1 behind)" "$L3"

h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "7.2.0" "" 0 "" "7.0.0,7.1.0,7.2.0"
d=$(plant_project "$h" "" "6.12.4")
render_lang it "$h" "$(payload_in "$d")"
has    "U16d the count speaks the language of the line" "(3 indietro)" "$L3"; quiet "U16d"

# U16e. The INSTALLED version is printed now, and it comes from a file that arrives with any
# cloned repository: an escape sequence in it must never reach the terminal.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "7.2.0" "" 0 "" "7.0.0,7.1.0,7.2.0"
d=$(plant_project "$h" "" "6.12.4$(printf '\033')]52;c;eA==$(printf '\007')")
render "$h" "$(payload_in "$d")"
hasnt  "U16e an escape in the manifest never reaches the terminal" "]52;" "$OUT"
has    "U16f and the notice falls back to the target alone" "bmad-method (7.2.0)" "$L3"; quiet "U16e"

# U16g. The longer notice still has to fit: past the right edge Claude Code cuts, so on a
# narrow terminal the count goes first, then the installed version.
h=$(new_home); plant_versions "$h" "0.11.1" "0.12.0" "6.12.0" "" 0 "0.12.0,0.11.1" "6.10.0,6.11.0,6.12.0"
d=$(plant_project "$h" "" "6.10.0")
render_at 70 "$h" "$(payload_in "$d")"
_bl=$(printf '%s\n' "$OUT" | grep "⬆")   # line 2 folds at this width, so the notice is not always line 3
hasnt  "U16g at 70 columns the counts go"              "behind" "$_bl"
has    "U16h and the versions stay"                    "bmad-method 6.10.0 → 6.12.0" "$_bl"
equals "U16i and the line fits" "yes" "$( [ "$(printf '%s' "$_bl" | LC_ALL=en_US.UTF-8 awk '{print length($0)}')" -le 70 ] && echo yes || echo no)"
render_at 50 "$h" "$(payload_in "$d")"
has    "U16j at 50 columns only the targets remain"    "bmad-method (6.12.0)" "$(printf '%s\n' "$OUT" | grep "⬆")"
render_at 200 "$h" "$(payload_in "$d")"
has    "U16k with room, the full form"                 "bmad-method 6.10.0 → 6.12.0 (2 behind)" "$L3"; quiet "U16k"

# U16l. Only a FINAL release is counted, whatever the cache file holds.
h=$(new_home); plant_versions "$h" "0.11.1" "0.11.1" "7.2.0" "" 0 "" "6.11.0,7junk,7.1.0-next.1,7.2.0"
d=$(plant_project "$h" "" "6.10.0")
render "$h" "$(payload_in "$d")"
has    "U16l junk and prereleases in the cache are not counted" "(2 behind)" "$L3"; quiet "U16l"

# U16m. A fetch that reaches nobody keeps the cached lists WHOLE. `read` drops a last line
# with no newline, and the first version lost the newest release on every failed fetch.
h=$(new_home); mkdir -p "$h/bin"
printf '#!/bin/sh\nexit 1\n' > "$h/bin/curl"; chmod +x "$h/bin/curl"
{ echo "stamp=1"; echo "loop_latest=0.13.2"; echo "loop_installed="; echo "method_latest=7.2.0"; echo "method_next="
  echo "loop_releases=0.13.1,0.13.2"; echo "method_releases=7.0.0,7.1.0,7.2.0"; } > "$h/.claude/bmad-versions"
PATH="$h/bin:/usr/bin:/bin" BMAD_VERSIONS_OUT="$h/.claude/bmad-versions" bash "$REPO/bmad-versions.sh" >/dev/null 2>&1
has    "U16m a failed fetch keeps the method list whole" "method_releases=7.0.0,7.1.0,7.2.0" "$(cat "$h/.claude/bmad-versions")"
has    "U16n and the loop list"                          "loop_releases=0.13.1,0.13.2"       "$(cat "$h/.claude/bmad-versions")"

# U16. 🔴 THE CACHE DIRECTORY IS NOT FOLLOWED WHEN IT IS A SYMLINK. On a machine with no
# TMPDIR the path is in world-writable /tmp and any local user can guess it; pre-create it
# as a symlink and every cache write lands wherever they point. Here the symlink target is
# a file the "victim" owns, and the assertion is that it is not truncated.
# The symlink points at a DIRECTORY, which is the case that matters and the one an
# earlier version of this test missed: pointed at a file, `[ -d ]` rejects it anyway and
# the `-L` check is never exercised — the test passed with the defence removed. `-d`
# FOLLOWS a symlink, so a symlinked directory looks perfectly ordinary to it.
h=$(new_home)
mkdir -p "$h/attacker" "$h/tmp"
ln -s "$h/attacker" "$(cache_dir_of "$h")"
plant_versions "$h" "0.11.1" "0.12.0" "6.12.0" "" 86400
plant_fetcher "$h"
render "$h" "$(payload 22.5 41.2)"
equals "U16 a symlinked cache dir is refused, not followed" "" "$(/bin/ls "$h/attacker")"
has    "U16b and the line still draws"                      "5h" "$L2"; quiet "U16"

section "The fetcher, when the network only half answers"

# The helper is run with a PATH of fakes: no test may touch the network.
fake_net() {  # $1 dir, $2 gh behaviour (ok|fail), $3 npm behaviour (ok|fail)
    mkdir -p "$1/bin"
    if [ "$2" = ok ]; then printf '#!/bin/sh\necho v0.12.0\n' > "$1/bin/gh"
    else printf '#!/bin/sh\nexit 1\n' > "$1/bin/gh"; fi
    # The JSON is single-quoted INSIDE the generated script: without that, `sh` eats the
    # double quotes and the fake emits {latest:6.12.0} — which the real parser correctly
    # refuses, making the fixture look like a defect in the code under test.
    if [ "$3" = ok ]; then printf '#!/bin/sh\ncat <<EOF\n{"latest":"6.12.0","next":"6.13.0-next.1"}\nEOF\n' > "$1/bin/npm"
    else printf '#!/bin/sh\nexit 1\n' > "$1/bin/npm"; fi
    printf '#!/bin/sh\nexit 1\n' > "$1/bin/curl"
    printf '#!/bin/sh\nexit 1\n' > "$1/bin/bmad-loop"
    chmod +x "$1/bin/gh" "$1/bin/npm" "$1/bin/curl" "$1/bin/bmad-loop"
}
field_of() { sed -n "s/^$2=//p" "$1"; }

# F1. 🔴 A CHANNEL THAT COULD NOT BE ASKED KEEPS ITS PREVIOUS ANSWER. Before this, GitHub
# being down while npm was up wrote an EMPTY loop_latest beside a fresh stamp — hiding a
# real bmad-loop update for the six hours until the cache aged out, and leaving the status
# line unable to tell "nothing is newer" from "nobody could ask".
w=$(mktemp -d "$ROOT/fetch.XXXXXX")
printf 'stamp=1\nloop_latest=0.12.0\nloop_installed=0.11.1\nmethod_latest=6.11.0\nmethod_next=\n' > "$w/cache"
fake_net "$w" fail ok
PATH="$w/bin:/usr/bin:/bin" BMAD_VERSIONS_OUT="$w/cache" sh "$REPO/bmad-versions.sh" >/dev/null 2>&1
equals "F1  a failed channel keeps its old value" "0.12.0" "$(field_of "$w/cache" loop_latest)"
equals "F1b while the one that answered is updated" "6.12.0" "$(field_of "$w/cache" method_latest)"

# F2. The lease is atomic: a second fetcher arriving while one holds it does nothing at all
# rather than adding another detached network client.
w=$(mktemp -d "$ROOT/fetch2.XXXXXX")
printf 'stamp=1\nloop_latest=0.9.0\nmethod_latest=6.0.0\nmethod_next=\n' > "$w/cache"
fake_net "$w" ok ok
mkdir -p "$w/cache.lease"; printf '%s\n' "$(date +%s)" > "$w/cache.lease/ts"
PATH="$w/bin:/usr/bin:/bin" BMAD_VERSIONS_OUT="$w/cache" sh "$REPO/bmad-versions.sh" >/dev/null 2>&1
equals "F2  a held lease stops the second fetcher" "0.9.0" "$(field_of "$w/cache" loop_latest)"
rm -rf "$w/cache.lease"
PATH="$w/bin:/usr/bin:/bin" BMAD_VERSIONS_OUT="$w/cache" sh "$REPO/bmad-versions.sh" >/dev/null 2>&1
equals "F2b and once released it proceeds" "0.12.0" "$(field_of "$w/cache" loop_latest)"

# ================================================== 12. the version people are sent to
section "The version the README sends people to"

# 🔴 THE PUBLIC INSTALL COMMAND WAS BROKEN, and nothing here could see it. install.sh
# carried VERSION="1.0.4" and the README told everybody to curl `.../v1.0.4/install.sh`,
# while the newest tag ever pushed was v1.0.2 — so the one-line install in the README
# answered 404 for anyone who tried it. Checked against the real remote on 2026-09-05.
#
# Whether a TAG exists is a question for the network and not for this suite. What is local,
# free and was never checked is that the two files AGREE: a bump that touches one and
# forgets the other is exactly how the pair drifted apart.
_iv=$(sed -n 's/^VERSION="\([^"]*\)".*/\1/p' "$REPO/install.sh" | head -n1)
_rv=$(sed -n 's|.*/pacekeeper/v\([0-9][0-9.]*\)/install\.sh.*|\1|p' "$REPO/README.md" | head -n1)
equals "V1  install.sh and the README name the same version" "$_iv" "$_rv"
[ -n "$_iv" ] && ok || bad "V1b install.sh actually declares a VERSION" "a version" "nothing"

section "The installer, executed rather than read"

shim=$(mktemp -d "$ROOT/shim.XXXXXX")
cat > "$shim/date" <<'SHIM'
#!/bin/sh
case "$1" in
  +%Y%m%d-%H%M%S) echo "20260101-120000" ;;
  *) exec /bin/date "$@" ;;
esac
SHIM
chmod +x "$shim/date"

install_into() { HOME="$1" PATH="$shim:$PATH" sh "$INST" "${@:2}" > "$1/install.log" 2>&1; }

h=$(new_home)
install_into "$h" --yes
equals "I1  a fresh install exits clean" "0" "$?"
[ -f "$h/.claude/statusline.sh" ] && ok || bad "I1b the status line is in place" "present" "absent"
grep -q statusLine "$h/.claude/settings.json" && ok || bad "I1c settings.json is wired up" "statusLine" "absent"
grep -q '^PUBLISH_STATE=no' "$h/.claude/subscription.conf" && ok \
    || bad "I2  --yes never turns publishing on by omission" "PUBLISH_STATE=no" "$(cat "$h/.claude/subscription.conf")"

# The preview draws made-up numbers; none of them may land in the real home as account state.
for f in rate-limits.json quota-origin quota-state plan-seen plan-seen.named plan-changes.log; do
    [ -e "$h/.claude/$f" ] && bad "I1d the preview writes no $f into the real home" "absent" "$(cat "$h/.claude/$f")" || ok
done
has   "I1e the preview is still drawn" "[Opus 5]" "$(cat "$h/install.log")"
hasnt "I1f and it did not fail" "the preview failed" "$(cat "$h/install.log")"

# Installing again on a machine that has already run this status line: the runtime
# directories exist, and two of them are directories by design.
install_into "$h" --yes
equals "I3  a second install over the first" "0" "$?"

# An UPDATE with --yes must not flip publishing off for someone who had said yes: the
# key is written "no" only when it is absent (a first install).
conf "$h" "$(printf 'PUBLISH_STATE=yes\nRENEWAL_DAY=3\n')"
install_into "$h" --yes
grep -q '^PUBLISH_STATE=yes' "$h/.claude/subscription.conf" && ok \
    || bad "I3b --yes on an update keeps PUBLISH_STATE=yes" "PUBLISH_STATE=yes" "$(cat "$h/.claude/subscription.conf")"

h=$(new_home)
printf '#!/bin/sh\necho THE-USERS-OWN-LINE\n' > "$h/.claude/statusline.sh"
printf '{}\n' > "$h/.claude/settings.json"
install_into "$h" --yes; install_into "$h" --yes; install_into "$h" --yes
n=$(find "$h/.claude/.pacekeeper" -name '*.manifest' | wc -l | tr -d ' ')
equals "I4  three installs in one second keep three manifests" "3" "$n"
out=$(printf '\n' | HOME="$h" PATH="$shim:$PATH" sh "$INST" --restore 2>&1)
has   "I5  and the chooser can tell them apart" "(#1)" "$out"
install_into "$h" --uninstall --yes
has   "I6  uninstall goes back to before the FIRST one" "THE-USERS-OWN-LINE" "$(cat "$h/.claude/statusline.sh")"
grep -q statusLine "$h/.claude/settings.json" \
    && bad "I7  uninstall unwires settings.json" "no statusLine" "statusLine still there" || ok

h=$(new_home)
ln -s /etc/hosts "$h/.claude/statusline.sh"
install_into "$h" --yes
[ "$?" -ne 0 ] && ok || bad "I8  a symlink in the way is refused" "non-zero exit" "0"
[ -L "$h/.claude/statusline.sh" ] && ok || bad "I8b and the symlink is left alone" "still a symlink" "replaced"

h=$(new_home)
HOME="$h" PATH="$shim:$PATH" sh "$INST" < /dev/null > "$h/log" 2>&1
[ "$?" -ne 0 ] && ok || bad "I9  no terminal and no --yes: refuses" "non-zero exit" "0"

# PIPED IN, AS THE README SAYS TO. Every case above runs the installer as a FILE, and the one
# command the README hands out runs it from a pipe, where it has no file and no folder: from
# the first cut until 1.4.13 `curl … | bash` died on its first line with "BASH_SOURCE[0]:
# unbound variable" and nothing here noticed. curl is a shim serving this checkout, so the
# case needs no network; it is run from an empty folder, so nothing can be picked up next door.
pipeshim=$(mktemp -d "$ROOT/pipeshim.XXXXXX")
cat > "$pipeshim/curl" <<SHIM
#!/bin/sh
out=""; url=""
while [ \$# -gt 0 ]; do
    case "\$1" in -o) out="\$2"; shift ;; -*) ;; *) url="\$1" ;; esac
    shift
done
f="$REPO/\${url##*/}"
[ -f "\$f" ] || exit 22
# cat, never cp: the real curl creates a plain 644 file, and a cp would carry over the
# executable bit of this checkout, which is how the missing chmod (I10d) went unseen.
if [ -n "\$out" ]; then cat "\$f" > "\$out"; else cat "\$f"; fi
SHIM
chmod +x "$pipeshim/curl"
h=$(new_home); mkdir -p "$h/empty"
(cd "$h/empty" && HOME="$h" PATH="$pipeshim:$shim:$PATH" bash -s -- --yes < "$INST" > "$h/install.log" 2>&1)
equals "I10 piped into bash, as the README says, it installs" "0" "$?"
hasnt "I10b and it did not die on its own location" "unbound variable" "$(cat "$h/install.log")"
cmp -s "$REPO/statusline.sh" "$h/.claude/statusline.sh" && ok \
    || bad "I10c the fetched status line is the one installed" "identical" "different or absent"
# The status line starts the version fetcher only if it is executable: without the bit the
# update notice freezes on the last versions it knew, with no error anywhere.
for f in statusline.sh pacekeeper-quota bmad-versions.sh; do
    [ -x "$h/.claude/$f" ] && ok || bad "I10d $f is executable after a piped install" "executable" "not executable"
done

# ==================================================================== the components
section "Components: chosen at install, changed by running the installer again"

# Every name the installer offers is one the status line obeys. `plan` and `cost` were
# documented, and `plan` was even asked about, while nothing in the script read them.
for c in $(sed -n 's/^COMPONENTS="\(.*\)"$/\1/p' "$INST"); do
    grep -q "pk_off $c\b" "$SL" && ok || bad "C1  the status line obeys DISABLE=$c" "pk_off $c" "nothing"
done

# A transcript with a cache written a moment ago, so the dot has something to say.
cache_home() {
    local h; h=$(new_home)
    cp "$REPO/statusline-cache.py" "$h/.claude/"
    python3 - "$h/t.jsonl" <<'PY'
import datetime, json, sys
t = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.000Z')
u = {'input_tokens': 5, 'output_tokens': 5, 'cache_read_input_tokens': 900,
     'cache_creation_input_tokens': 100,
     'cache_creation': {'ephemeral_1h_input_tokens': 100, 'ephemeral_5m_input_tokens': 0}}
rows = [{'type': 'user', 'timestamp': t, 'message': {'role': 'user', 'content': 'x'}},
        {'type': 'assistant', 'timestamp': t, 'requestId': 'r1',
         'message': {'id': 'm1', 'model': 'claude-opus-4-8', 'usage': u}}]
open(sys.argv[1], 'w').write(''.join(json.dumps(r) + '\n' for r in rows))
PY
    printf '%s' "$h"
}
h=$(cache_home); render "$h" "$(payload 22.5 41.2 "" "" "$h/t.jsonl")"
has   "C2  the cache dot is drawn by default"        "cache ⬤" "$L1"
conf "$h" "DISABLE=cache"; render "$h" "$(payload 22.5 41.2 "" "" "$h/t.jsonl")"
hasnt "C2b DISABLE=cache takes the dot and its time" "⬤" "$L1"; quiet "C2b"
has   "C2c and leaves its neighbours alone"          "12%" "$L1"
has   "C2d including line 2"                         "7d" "$L2"

h=$(new_home)
render "$h" "$(payload 22.5 41.2)"
has "C3  before: context" "12%" "$L1"; has "C3  before: effort" "[high]" "$L1"
has "C3  before: 5h" "5h left" "$L2"; has "C3  before: 7d" "7d" "$L2"; has "C3  before: billing" "Max 5x" "$L2"
conf "$h" "DISABLE=context"; render "$h" "$(payload 22.5 41.2)"; hasnt "C3b context off" "12%" "$L1"; quiet "C3b"
conf "$h" "DISABLE=effort";  render "$h" "$(payload 22.5 41.2)"; hasnt "C3c effort off" "[high]" "$L1"
conf "$h" "DISABLE=5h";      render "$h" "$(payload 22.5 41.2)"; hasnt "C3d 5h off" "5h left" "$L2"; has "C3d and 7d stays" "7d" "$L2"
conf "$h" "DISABLE=7d";      render "$h" "$(payload 22.5 41.2)"; hasnt "C3e 7d off, pace included" "7d" "$L2"; has "C3e and 5h stays" "5h left" "$L2"
COLUMNS=40 render "$h" "$(payload 22.5 41.2)";                   hasnt "C3f nor on a narrow terminal" "7d" "$OUT"
conf "$h" "DISABLE=billing"; render "$h" "$(payload 22.5 41.2)"; hasnt "C3g billing off" "Max 5x" "$L2"
conf "$h" "DISABLE=5h,7d,billing"; render "$h" "$(payload 22.5 41.2)"; equals "C3h line 2 gone when all of it is off" "1" "$NLINES"; quiet "C3h"

h=$(new_home); mkdir -p "$h/.claude/plans/piani-in-corso/x"
printf '**Status:** in progress\n\n## Piece 1\n\n- [x] one\n- [ ] two\n' > "$h/.claude/plans/piani-in-corso/x/PLAN.md"
render "$h" "$(payload 22.5 41.2)";                       has   "C4  a plan is drawn" "⛭" "$L1"
conf "$h" "DISABLE=plan"; render "$h" "$(payload 22.5 41.2)"; hasnt "C4b DISABLE=plan takes it off" "⛭" "$L1"; quiet "C4b"

h=$(cache_home); render "$h" "$(payload "" "" "" "" "$h/t.jsonl")"; has   "C5  an API user sees the cost" "≈" "$L1"
conf "$h" "DISABLE=cost"; render "$h" "$(payload "" "" "" "" "$h/t.jsonl")"; hasnt "C5b DISABLE=cost takes it off" "≈" "$L1"

# --- the installer, without a terminal ---
h=$(new_home)
install_into "$h" --disable cache; [ "$?" -ne 0 ] && ok || bad "C6  --disable before any install is refused" "non-zero" "0"
conf "$h" "$(printf '# mine\nRENEWAL_DAY=3\nPUBLISH_STATE=yes\n')"
install_into "$h" --yes
cp "$h/.claude/settings.json" "$h/settings.before"
install_into "$h" --disable cache
equals "C7  --disable exits clean" "0" "$?"
c7=$(cat "$h/.claude/subscription.conf")
has "C7b it writes the line" "DISABLE=cache" "$c7"
has "C7c and keeps the rest" "$(printf '# mine\nRENEWAL_DAY=3\nPUBLISH_STATE=yes')" "$c7"
cmp -s "$h/settings.before" "$h/.claude/settings.json" && ok || bad "C7d settings.json is not touched" "identical" "changed"
ls "$h/.claude" | grep -q '^subscription.conf.pacekeeper-.*bak$' && ok || bad "C7e the settings are backed up first" "a .bak" "none"
install_into "$h" --disable git,cache
has   "C8  twice does not double it" "DISABLE=cache,git" "$(cat "$h/.claude/subscription.conf")"
install_into "$h" --enable cache
equals "C8b --enable takes out one name" "DISABLE=git" "$(grep DISABLE "$h/.claude/subscription.conf")"
install_into "$h" --yes
equals "C8c an update with --yes keeps it" "DISABLE=git" "$(grep DISABLE "$h/.claude/subscription.conf")"
install_into "$h" --enable=git
grep -q DISABLE "$h/.claude/subscription.conf" && bad "C8d nothing off, no line" "absent" "present" || ok
install_into "$h" --disable cache,nonsense
[ "$?" -ne 0 ] && ok || bad "C9  an unknown name is refused" "non-zero" "0"
grep -q DISABLE "$h/.claude/subscription.conf" && bad "C9b and none of the list is applied" "absent" "present" || ok
conf "$h" "$(printf 'DISABLE=git, fromthefuture\n')"
install_into "$h" --disable cache
equals "C10 spaces are cleaned, unknown names carried over" "DISABLE=git,fromthefuture,cache" "$(cat "$h/.claude/subscription.conf")"

# --- the installer, with a terminal ---
# A pseudo-terminal, because the questions are read from /dev/tty and nothing less reaches
# them. $1 home, $2 the answers, one per question, separated by |; the rest is arguments.
answer_into() {
    local home="$1" answers="$2"; shift 2
    HOME="$home" PATH="$shim:$PATH" python3 - "$answers" sh "$INST" "$@" > "$home/install.log" 2>&1 <<'PY'
import os, pty, select, sys, time
answers = sys.argv[1].split('|')
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
buf, end = b'', time.time() + 60
while time.time() < end:
    if not select.select([fd], [], [], 1)[0]:
        continue
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    os.write(1, data)
    buf += data
    # Every question ends with its default in brackets and a space: `[y]\x1b[0m `.
    if buf.endswith((b']\x1b[0m ', b'] ')):
        buf = b''
        os.write(fd, (answers.pop(0) if answers else '').encode() + b'\n')
else:
    os.kill(pid, 9)
sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]) if hasattr(os, 'waitstatus_to_exitcode') else os.waitpid(pid, 0)[1] >> 8)
PY
}
h=$(new_home)
answer_into "$h" "en|n|3 effort|bogus||n"
equals "C11 a first install asks, and exits clean" "0" "$?"
has    "C11b it offers the cache among the components" "prompt-cache dot" "$(cat "$h/install.log")"
has    "C11c an unknown answer is named" "no component called" "$(cat "$h/install.log")"
equals "C11d a number and a name both work" "DISABLE=cache,effort" "$(grep DISABLE "$h/.claude/subscription.conf")"

# Enter through everything: not one setting of the previous install may move.
conf "$h" "$(printf 'RENEWAL_DAY=3\nUI_LANG=de\nDISABLE=cache\nPUBLISH_STATE=yes\n')"
answer_into "$h" ""
equals "C12 a re-run with Enter everywhere exits clean" "0" "$?"
equals "C12b and changes nothing" "$(printf 'RENEWAL_DAY=3\nUI_LANG=de\nDISABLE=cache\nPUBLISH_STATE=yes')" "$(cat "$h/.claude/subscription.conf")"
answer_into "$h" "y|||git"
equals "C12c a re-run adds one component to those off" "DISABLE=cache,git" "$(grep DISABLE "$h/.claude/subscription.conf")"
has    "C12d and leaves publishing on" "PUBLISH_STATE=yes" "$(cat "$h/.claude/subscription.conf")"
answer_into "$h" "cache" --components
equals "C13 --components switches one back on" "DISABLE=git" "$(grep DISABLE "$h/.claude/subscription.conf")"
hasnt  "C13b and asks nothing else" "Language" "$(cat "$h/install.log")"

# ================================================================== autonomous mode
section "Autonomous mode: presence and the level it was set to"

out=$(bash "$SL" --self-test-auto 2>&1)
has   "A1  the auto self-test runs every case and fails none" "casi=23 passati=23 falliti=0" "$out"

h=$(new_home)
mkdir -p "$h/.claude/auto-sessions/20261015-1100" "$h/.claude/triade"
printf 'sid-auto\n' > "$h/.claude/auto-sessions/20261015-1100/MAIN_SESSION_ID"
printf '# Queue\n\nINTENSITY: **staffetta** (until 08:00, then **max**)\n' > "$h/.claude/auto-sessions/20261015-1100/QUEUE.md"
printf 'presente\n' > "$h/.claude/triade/PRESENZA"
render "$h" '{"session_id":"sid-auto","workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"}}'
has   "A2  the bracket names presence and level" "[auto: present · staffetta]" "$L1"
quiet "A2"
printf 'INTENSITY: **DISATTIVATA** (stopped)\n' > "$h/.claude/auto-sessions/20261015-1100/QUEUE.md"
render "$h" '{"session_id":"sid-auto","workspace":{"current_dir":"/tmp"},"model":{"display_name":"Opus 5"}}'
hasnt "A3  a deactivated session shows no bracket" "[auto" "$L1"

# ================================================================== the count
printf '\n'
TOTAL=$((PASS + FAIL + SKIP))
printf '%d cases: %d passed, %d failed, %d skipped\n' "$TOTAL" "$PASS" "$FAIL" "$SKIP"
if [ "$TOTAL" -eq 0 ]; then
    printf 'no case ran at all, which is not a pass\n' >&2
    exit 2
fi
if [ "$FAIL" -gt 0 ]; then
    printf 'failed:%s\n' "$FAILED_NAMES" >&2
    exit 1
fi
exit 0
