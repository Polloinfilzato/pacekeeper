# —pacekeeper—>

**A status line for Claude Code that tells you whether you are ahead of or behind your pace.**

🇬🇧 English · 🇮🇹 Italiano · 🇫🇷 Français · 🇩🇪 Deutsch · 🇪🇸 Español · 🇯🇵 日本語 · 🇨🇳 中文 — the labels
follow your locale; every figure, glyph and colour is the same in all seven.

Every status line shows you how much quota you have burned. `42% used` is a fact, and it is
useless on its own — it does not tell you whether 42% on a Tuesday is comfortable or reckless.
`—pacekeeper—>` answers the question you are actually asking:

```
7d d3/7 left 58% · resets in 4d 6h (today still 0.9% of 14.3%) (+2.7% | +4h 34m)
```

Read it as: *you are on day 3 of a 7-day window, you have 58% left, and out of a day worth 14.3%
you can still spend 0.9% before it is over without eating into the days that come after — and at
the average pace
you are 2.7 points above the even spread — your quota runs out 4 hours and 34 minutes before the
window does — so you are a little ahead of yourself.* When the first bracket goes red you are borrowing from tomorrow; when the second turns
amber you are burning faster than the window refills.

```
 pacekeeper   main* ↑1 ██████░░░░ 62% (186K/300K)🗜️ [Opus 5 - 1M] [high]
  5h left 78% · resets in 1h 12m (-2h 42m)   │   7d d3/7 left 58% · resets in 4d 6h (today still 0.9% of 14.3%) (+2.7% | +4h 34m)   │   Max 5x (-12d)
  bmad 7-4 ⏵ 47m (dev-running)
```

Every figure above was produced by `statusline.sh` itself from a made-up payload, not typed in:
the three brackets are consistent with each other because the same arithmetic made them.

---

## Install

```bash
git clone https://github.com/Polloinfilzato/pacekeeper.git
cd pacekeeper
./install.sh
```

Or, without cloning — note the **version tag**, not a branch, so what you install is something
that was actually tried rather than whatever was pushed a minute ago:

```bash
curl -fsSL https://raw.githubusercontent.com/Polloinfilzato/pacekeeper/v1.4.26/install.sh | bash
```

The questions still work through a pipe: they are read from your terminal, not from standard
input. But cloning is listed first on purpose — this is a script that edits your Claude Code
configuration, and being able to read it before running it should not cost you anything.

The installer asks four short questions, patches `~/.claude/settings.json`, and puts four files
into `~/.claude`: the status line, its two helpers, and `pacekeeper-quota`.

```bash
./install.sh --yes        # take every default, ask nothing
./install.sh --uninstall  # put the machine back the way it was before the first install
./install.sh --restore    # list every backup with its date and pick one

./install.sh --components       # only choose which components are shown
./install.sh --disable cache    # switch components off (a,b,c for several)
./install.sh --enable cache     # switch them back on
```

One of the questions is **which components you want**: a numbered list, where a number or a name
switches one off or on. The last three commands change that choice later without reinstalling
anything — the component stays in the code, it is just not drawn — and they work through the pipe
too, with `| bash -s -- --disable cache`. The names are in [Configuration](#configuration).

**Nothing is overwritten without a backup**, named `<file>.pacekeeper-<date>-<time>.bak` next to
the original, and a backup is never overwritten either — not even by another backup taken in the
same second. If you already have a status line, it says so, shows you what it is, and asks before
replacing it. A symlink in place of any file it would touch stops the install rather than being
written through.

Each install also writes a **manifest** under `~/.claude/.pacekeeper/`, recording which files
existed beforehand. That is what makes uninstall honest: a backup file can say *what a file used to
contain*, but only the manifest can say *this file did not exist at all* — so `--uninstall` puts
back what was yours and removes what was ours, including the runtime state written since. Undoing
is itself undoable: whatever was in place a moment ago is backed up first.

### Requirements

| | |
|---|---|
| **Claude Code** | built and tested against 2.1.259 |
| **bash** | 3.2+ — the bash macOS already ships is enough |
| **jq**, **python3** | required |
| **git** | optional; the git block hides without it |
| **A Nerd Font** | optional; only the git icons need it |

**Tested on macOS only.** The shell is written to be portable and the one BSD-specific call is
guarded with a GNU fallback, but nobody has run this on Linux yet — so treat Linux as unverified
rather than supported, and please report what happens.

**It depends on fields Anthropic does not document.** The whole thing is built on the JSON Claude
Code hands to a status line command, whose shape is not part of any published contract. Every
block degrades to silence when a field it wants is missing, which is the only guarantee that can
honestly be offered: an update could take any of these numbers away without warning.

---

## Update

The same command, at the newer tag — the installer is the updater:

```bash
curl -fsSL https://raw.githubusercontent.com/Polloinfilzato/pacekeeper/v1.4.26/install.sh | bash
```

or, from a clone, `git pull && ./install.sh`. What happens on a machine that already has it:

- it notices a status line is configured (yours), backs it up like any other file, and asks
  before replacing it — that is the update; answer yes;
- **your settings survive.** `~/.claude/subscription.conf` is amended key by key, never rewritten:
  the four questions are asked again with your previous answers as the defaults, so Enter keeps
  each one as it was.
  With `--yes` nothing is asked and nothing of yours is changed — an update with `--yes` is a
  two-second, no-questions refresh of the five files;
- the runtime state (`quota-origin`, the shared snapshot) is left where it is, so the line does not
  forget the mid-window restart it had already seen;
- if the new version disappoints, `./install.sh --restore` lists every backup with its date and
  puts the previous one back.

There is no separate version command: the tag in the URL you ran is the version you have.

---

## Why another status line

There are good ones already, and most of them are prettier. This one exists because it survives
the four situations where a plain percentage quietly lies to you.

### 1. It reports your pace, not your total

The daily balance (`today still 0.9%` / `today over by 3.2%`) divides what is left by the days
that are actually left, and compares it to what you have already spent. The figure after `of` is
the yardstick — what one full day is worth, `14.3%` in an ordinary week — so the same `0.9%` is
never mistaken for a seventh on a window that has only four days to give. It answers *"have I been
working too much or too little so far?"* — not *"how hard could I still push?"*

**It is a heuristic, and it is worth being honest about what kind.** It applies one policy — spend
the window evenly across the days it has left — to one number. Anthropic does not publish a daily
allowance, so this is not a measurement of what you are permitted to spend; it is a pace you have
chosen to hold yourself to, made visible. It knows nothing about the five-hour cap running
alongside it, about how much a given piece of work is worth doing, or about anything happening
server-side. Read it as a speedometer, never as a permit.

### 2. It survives a counter reset in the middle of a window

The weekly counter sometimes drops to zero without the weekly deadline moving. A naive display
then shows `0% used` and lets you spend as if you had seven days, when you may have two.

*These are observations, not documented behaviour.* Measured on one account on 2026-09-01 and
2026-09-03, on Claude Code 2.1.259: once when a new model shipped, once at a billing renewal that
coincided with a plan change. Anthropic documents none of this, the two causes were not separated,
and it may not generalise. The code treats a drop of ten points or more **that lands at 15% or
below** as a restart, which is a guess about a cause from an effect — and a deliberately
conservative one, since believing in a restart that did not happen shortens the window rather than
lengthening it. The landing condition was added after a drop from 82% to 72% (2026-09-11) was read
as a restart: a counter that has just gone back to zero cannot read 72% six minutes later, and
without that check the window shrank from seven days to two on a figure that was never true. A
drop that lands high is the server correcting its own number, and the nominal window holds.

`—pacekeeper—>` notices the restart, remembers when it happened, and says so:

```
7d d1/2 left 100% · resets in 1d 14h (today still 36.8% of 63.2%)
     ↑                                                    ↑
     the denominator turns orange: your 100%              and the yardstick says what a
     has to last 1 day and 14 hours, not 7 days.          day is worth now: 63.2%, not the
     The full day after today keeps its 63.2%;            14.3% of an ordinary week.
     the 36.8% left is today's.
```

The colour is the emphasis; the number is the information. Pipe the line into a file, or read it
without seeing colour, and `/2` still tells you everything you need.

This is measured behaviour, not a theory. It fired twice in one week.

### 3. It arbitrates between your open sessions

Claude Code hands the usage numbers to the status line process of *each* session, on stdin. Ten
open windows means ten processes writing the same shared file — and a window that has been idle
for two days keeps rewriting its stale snapshot over the live one, with a fresh timestamp on it.

The failure is silent and it errs the permissive way: the brake reads a low number and lets you
through. `—pacekeeper—>` ranks snapshots by the fields an idle writer cannot fake — the five-hour
deadline and the weekly one — and declines to write when it cannot show it is the fresher one. In
practice that is what stops a window left open since yesterday from speaking for today.
Once the five-hour window has closed, a snapshot with none of its own can still be drawn but
can no longer lower the weekly figure, and it never decides where the week started: an idle
window used to pass for a counter that had restarted, and shortened the week by a day.

**What it does NOT do, stated plainly, because the difference matters.** The payload carries no
observation timestamp, so two snapshots sharing a five-hour deadline cannot be ordered at all;
inside that window the rule assumes consumption only rises, which is true except in the minutes
after a mid-window counter reset.

The concurrent race is fixed — the comparison is locked — but **the ordering ambiguity is not, and
a lock cannot fix it**: serialising two writers does not tell you which of their snapshots was
observed first. This is a mitigation, not a guarantee, and it cannot become one without a field the
input does not carry. It is why the published file carries `ts`, and why `pacekeeper-quota` refuses a reading
older than five minutes rather than trusting the arbitration to have been right.

### 4. It reads the cache TTL instead of assuming it

The prompt cache TTL is not a constant: 5 minutes by default, 1 hour when Claude Code asks for
it, back to 5 minutes if your account goes into overage. Every turn that writes to the cache
declares which one it used, in `usage.cache_creation`. `—pacekeeper—>` reads that field, so the
countdown is right on your account rather than right on someone else's.

It also counts from the **start** of the request, not the end — generation time is time already
spent — so the countdown never promises minutes you do not have.

---

## What can appear on the line

Nothing here is mandatory. **Every block disappears on its own when it has nothing to say**, so
what you see depends on what you actually use. Blocks that need a tool you do not have installed
never render at all.

### Line 1 — this window

| Block | Looks like | When it appears |
|---|---|---|
| **Folder** | `pacekeeper` | always |
| **Git** | ` main*+ ↑2 ↓1` | inside a git repository |
| **Context** | `██████░░░░ 62%` / `██████░░░░ 62% (186K/300K)🗜️` | once the conversation has a measurable size |
| **Cache** | `cache ⬤  47m` / `cache ◌` | when the transcript is readable |
| **Plan register** | `⛭ 2/3 · 4/9` | when a long-running plan file exists |
| **Model** | `[Opus 5 - 1M]` | always; the size is the model's context window, when Claude Code sends it |
| **Effort** | `[high]` | when a reasoning effort level is set |
| **Auto** | `[auto: presente · max]` / `[auto: assente · bassa]` | only in the session driving an unattended `/auto` run — see below |
| **Session cost** | `≈$0.42` | **API users only** — hidden on subscriptions, where it would be a fiction |

**Git.** `*` means tracked changes, `+` means untracked files, `↑N` commits you have not pushed,
`↓N` commits you have not pulled. The branch is green when the tree is clean and orange when it
is not. Uses Nerd Font glyphs, so without one of those fonts you will see two placeholder boxes
where the icons are. Cached for a few seconds, because `git status` on a large repository is not
free — which means it can be a few seconds behind reality.

**Context.** A ten-block bar plus the percentage. This is the one number people mistake for
progress: it is how full *this conversation* is, and it has nothing to do with how much
subscription you have left. Since Claude Code 2.1.336 the percentage is measured against the
auto-compact window, as `/context` does, not against the model's full window. Compaction fires
when about 33,000 tokens are left, which is a different percentage on every window size, so the
colour follows the distance from that point rather than a fixed figure: orange from 80% of the
way to compaction, red from 95%. Red means the conversation is about to be compacted.

| Window | Compaction at | Orange from | Red from |
|---|---|---|---|
| 200K | 83.5% | 66.8% | 79.3% |
| 300K | 89.0% | 71.2% | 84.6% |
| 400K | 91.8% | 73.4% | 87.2% |
| 1M | 96.7% | 77.4% | 91.9% |

The window is worked out from the token count Claude Code sends alongside the percentage, and
`CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` and `CLAUDE_CODE_MAX_OUTPUT_TOKENS` are taken into account. A
Claude Code that sends no token count gets a fixed orange from 70% and red from 85%.

The model label carries the size of the model's context window (`[Opus 5 - 1M]`). When
compaction comes at that size, the percentage is a share of it and nothing more is shown. When
an auto-compact window smaller than the model's is in force — an `autoCompactWindow` setting,
say — a bracket with a clamp follows the percentage: the tokens the conversation holds, out of
the window it will be compacted at (`62% (186K/300K)` and the clamp, on a 1M model compacting
at 300K). Claude Code does not send that window, so it is worked out from the token count and
the rounded percentage, which pin it between two bounds; each session remembers its bounds and
narrows them on every refresh. The window is printed only once those bounds round to a single
figure no more than a tenth away from the truth — a round setting such as 300K comes out exact —
and until then, or while the model window still fits the figures, the bracket is left out
rather than guessed.

**Cache.** `⬤` with a countdown means the prompt cache for this session is still warm: picking
the conversation back up costs a fraction. `◌` means it has gone cold and the next turn re-buys
the whole context at full price. It turns orange in the last quarter of an hour. While you are
working it stays green on its own — every read refreshes the timer for free — so it is a
*resume-or-wait* signal, not a stopwatch on your thinking.

**Plan register.** For long jobs whose real memory is a `PLAN.md` (or `PIANO.md`) file rather
than the conversation. `2/3 · 4/9` reads: **4 of 9 tasks done across the whole plan**, and you are
in piece 3, where 2 of its tasks are done. The total comes first because it is the number people
say out loud. It reads both markdown table rows and `- [x]` checklists, and it
fades out ten minutes after the plan is complete instead of sitting there forever.

**Auto.** For people who run Claude Code unattended through the author's `/auto` skill (shipped
separately): the session that drives such a run says so, and whether the human declared himself
present or away — because a queue of guards behaves differently in the two cases, and the one
question you ask when you sit back down is *«is this the session that is running the night?»*.
It reads the markers that skill writes under `~/.claude/auto-sessions/`; with nothing there it
never appears. After the dot comes the level the run was set to (`max`, `alta`, `media`,
`bassa`, `staffetta`, …), read from the first `INTENSITY:` line of the queue file the same way the
skill's own governor reads it; `gov` after it means the governor, not the human, wrote that
level. A session whose level reads `DISATTIVATA` has been stopped and shows nothing.
`DISABLE=auto` switches it off.

**Session cost.** A theoretical pay-per-use figure summed from the transcript at list API prices.
It is deliberately **hidden for Claude.ai subscribers**, because for them it does not correspond to
any money that changes hands and would be actively misleading. It also disappears when the
transcript contains a model whose price it does not know: a hard-coded table goes stale every time
a model ships, and a cost that is quietly wrong is worse than no cost at all.

### Line 2 — this account

| Block | Looks like | When it appears |
|---|---|---|
| **5-hour window** | `5h left 44% · resets in 2h 16m (+4m)` | on a Claude.ai subscription |
| **7-day window** | `7d d3/7 left 58% · resets in 4d 6h (today still 0.9% of 14.3%)` | on a Claude.ai subscription |
| **7-day pace** | `(+17.3% \| +1d 5h)`, in brackets on the 7-day block — or `7d pace +17.3% \| +1d 5h` on its own when the line is too narrow | with the 7-day window |
| **Plan & billing** | `Max 5x (-12d)` | plan always; the countdown once you configure the date |

**The two windows.** Both percentages are *remaining*, not used, so bigger is always better and
the colour never contradicts the number. Green above 25% left, orange below, red below 10%.

**The pace, in brackets on the 5-hour block.** `(+4m)` is *how much sooner the quota runs out than
the window reopens*. Both halves of that sentence are already on the line and neither of them
answers the question you are actually asking, which is whether you are going too fast.

```
quota left, expressed as window time  =  5h × (100 − used%)
pace                                  =  time to the reset  −  that
```

| | |
|---|---|
| `(+4m)` | the quota dies four minutes before the pump reopens — a shade too fast |
| `(-2h 44m)` | nearly three hours' worth of quota will expire unused — room to push |
| `(0m)` | the two run out together |

It is built as a difference of *times*, not of percentages, because that is what behaves at the
edges: at the top of a fresh window — five hours left, nothing spent — it reads `0m` rather than
accusing you of being behind, and half an hour later with nothing spent it reads `-30m`, which is
exactly the half hour of window that went by.

**The same pace, for the week.** `(+1g 5h)` answers the identical question over the seven-day
window, and it is the same arithmetic with a different denominator:

```
allowance left, expressed as window time  =  7d × (100 − used%)
pace                                      =  time to the reset  −  that
```

| | |
|---|---|
| `+1g 5h` | the weekly allowance dies a day and five hours before the window reopens |
| `-8h` | eight hours' worth of allowance will expire unused |
| `0h` | the two run out together |

**The same pace in points, next to the time.** `(+2.7% | +4h 34m)`: the first half is how far you
are above the average, in the same percentage points as the rest of the block. The average spends
the 100% evenly over the window, so by now it would have used `100 × elapsed / window`; the
distance from it is `used% − that`, which works out to exactly `100 × pace / window`. One fact in
two units, never a second opinion: the two halves always carry the same sign, and when the time
reads `0h` the points read `0%`. Like the time, it is measured over the window's real length, so
after a counter restart a point is a larger share of a shorter week.

Three things about it are deliberate.

*The denominator is the window's real length, not a hard 7.* After a counter restart mid-window the
100% in hand has fewer days to cover — the `/2` case above — and a hard 7 would spread the
allowance over days it does not have and report room that is not there.

*It does not replace `today still 0.9%`.* They are one fact in two units, and they can honestly
disagree by up to a day, because the daily balance budgets the whole of the current day up front
while the pace counts the hours of today that are still in front of you. (The share of one full
day is taken from the window's real length in seconds, not from a rounded day count — a window of
4 days and 7 hours gives each full day 23.2%, not the 20% that "five days" would suggest — and
since 1.4.0 that share is printed in the bracket, `of 23.2%`, instead of being left for you to
work out.) The percentage is the approximation; keep both, because the percentage is also the
figure the spend guard enforces.

*The two brackets run on two different clocks, and it shows.* The pace `(+17h 15m)` is built from
the time left to the reset, so it moves every minute whether you work or not. The daily balance
`(today over by 0.5%)` is built from the used percentage — which Claude Code hands over as a
**whole number** (30, 31, 32 — never 31.4) — and from the day's ceiling, which does not move until
the next 08:00. So the balance does not glide: it stands still for as long as the counter stays on
the same integer, then jumps a full point when the server ticks it over. On a large plan one point
is a lot of work — measured on 2026-09-15 on Max 20x, it took about fifty minutes of steady use to
move from 31 to 32. Watching one bracket crawl while the other sits frozen is not a fault; it is
the signature of that difference, and the granularity is the server's, not this script's — it
cannot invent decimals it never receives.

*It sits in brackets on the end of the 7-day block, the same shape as the 5-hour one, whenever
there is room for it.* The information is the same kind, so it should read the same way. But the
two blocks are not the same length: the 5-hour block carries one bracket group and the 7-day block
already carries one, so a second takes the line past 60 columns — and a block is never folded in
half, so a block that cannot fit gets truncated, which on a status line means gone rather than
ugly. Hence: in brackets when it fits, and a block of its own when it does not. The standalone form
carries a `7d pace` label so a bare `+1g 5h` after a separator can never be mistaken for the
five-hour figure.

Its bands are the five-hour ones scaled to a window 33.6 times longer, rounded to units anybody
reads: **red above `+24h`**, **amber `+8h` to `+24h`**, **green `-24h` to `+8h`**, **yellow below**.

**The bands are asymmetric on purpose.** Being blocked costs more than leaving quota on the table,
so the strict side is the fast one:

| Pace | |
|---|---|
| above `+45m` | **red** — the better part of an hour of wall ahead of you |
| `+15m` to `+45m` | **amber** — running a little hot |
| `-45m` to `+15m` | **green** — on pace |
| below `-45m` | **yellow** — nothing is wrong, but you could be using more |

Yellow is not a warning about a problem. It is the one colour that tells you the quota you are
paying for is about to evaporate unused.

**The daily balance** in brackets is the heart of the thing: `today still 0.9%` is what you can
still spend before you start borrowing, and `today over by 3.2%` in red is how much you have
already borrowed. The `of 14.3%` after it is the share of one full day — the yardstick the balance
is measured against — and it is printed every day, not only when the window is short, because a
reader who sees `of 14.3%` all week is the one who notices `of 23.2%` the morning after a counter
restart. On a terminal too narrow for the full block the yardstick is the first thing dropped
(`today still 0.9%`, the pre-1.4.0 form): a block is never folded in half, and a bracket cut at
the right edge is worse than a shorter one. The "day" runs from one reset to the next — 08:00 to 08:00, whatever your
account's hour is — not from midnight, because that is the boundary Anthropic actually enforces.

**Plan & billing.** The plan name is read from your account profile, not typed in by hand, so it
follows an upgrade or a downgrade on its own. The billing countdown is the one thing Claude Code
does not expose, so it is the one thing you configure — and the installer walks you through
finding it, including the exact prompt to hand to Claude Code so it can look it up for you.

The countdown to the next charge sits in brackets on the plan name: `Max 5x (-12d)` is twelve
days to go, `(tomorrow)` and `(today)` turn green, and inside the last day it counts hours,
`(-5h 12m)`. If the plan name is not known, the bracket would have nothing to hang on, so the
charge keeps its words: `billed in 12d`.

The countdown knows the *instant*, not just the day: a subscription that renewed at 15:41 stops
saying "today" at 15:41, not at midnight.

**And it follows an upgrade.** An upgrade is charged at once and restarts the billing cycle from
that moment (measured on a receipt: the unused days of the old plan refunded pro rata, the
anniversary moved to the day of the upgrade); a downgrade is scheduled and lands on the old
anniversary. So when the plan name changes, pacekeeper appends a line to
`~/.claude/plan-changes.log` with the interval the change must have happened in, and on an
upgrade rewrites `RENEWAL_DAY` and `RENEWAL_TIME` to the moment it was noticed — which is when
Claude Code next refreshed your profile, not when the card was charged. The exact minute is on the
receipt e-mail; the note it leaves in the config says so. A `TIER=` override, or a fixed
`RENEWAL=` date, switches this off: a hand-typed plan is a statement, not an observation.

**Ultra is read by name.** An Ultra account carries the same rate tier as Max 20x in Claude Code's
profile, so the tier alone would label it `Max 20x`. The plan name sits in a separate field that
Claude Code writes after a `/login`; when it says Ultra, the line says `Ultra`, and the ranking is
Pro < Max 5x < Max 20x < Ultra. On an account that was already Ultra before this version, the
first `Max 20x -> Ultra` is logged as a `relabel` and moves nothing: the upgrade had already been
logged, under the old name.

**With no five-hour window, the week gets a bar.** Ultra has no five-hour window, so the week
is the only thing to read at a glance, and it is drawn (same made-up payload as above: 38% used,
half the window gone):

```
  7d ███████▋░░│░░░░░░░░░ d4/7 left 62% · resets in 3d 12h (today still 19.1% of 14.3%) (-12.0% | -20h 10m)   │   Ultra
```

Twenty cells of 5%, filled in eighths; the `│` stands where a constant pace would be now, so a
fill past it is a week spent too fast. The fill takes the colour of the pace bracket beside it. And because the weekly figure
arrives in whole points, and on Ultra a point takes about twice as long to go by, the line
estimates the fraction since the last step from this machine's readings log, `left ~62%`, with
the `~` saying so. It never estimates after a pause (the next step overdue by half a step), and
the estimate stays on the line: `week_used_pct` in `quota-state` and every published reading
carry the whole point the server sent. A plan with a five-hour window draws exactly what it
drew before.

And with no five-hour window the weekly reading is shared between sessions: a session idle
since yesterday is still handed yesterday's figure by Claude Code, so it draws the shared one
whenever that comes from a newer model response for the same week.

### One five-hour reading, shared by every session

Claude Code hands **each session its own snapshot** of the rate limits, taken at that
session's last API call. A terminal left alone for forty minutes therefore draws a
forty-minute-old percentage: the same account shows a different `5h left …` and a different
pace in every window, and the oldest session is the most wrong.

Every session publishes its snapshot to the shared file, and every session **adopts the
shared value whenever it is ahead of its own**. An idle terminal shows what the working one
has just seen.

The ordering does not come from a clock, which is what makes it safe: **within one window
consumption cannot fall**, so among snapshots naming the same `five_hour_resets_at` the
highest percentage is necessarily the most recent. No timestamps to compare, no daemon, no
clock skew to reason about.

What it honestly is not: the true current consumption. It is the freshest reading *any*
session has been handed. With everything idle, all windows agree on the same slightly old
number — still strictly better than all of them disagreeing, and the best obtainable:
nothing on the machine knows the account's usage except through a snapshot given to a
session. The countdown is unaffected either way, because the reset is a wall-clock deadline
shared by the whole account.

### Line 3 — the bmad-loop run

For users of [bmad-loop](https://pypi.org/project/bmad-loop/), the unattended story-runner.

**It has a line to itself, and only when there is something to say.** It used to ride at the end of line 2,
behind both quota windows and the renewal countdown. Three blocks and two separators come first,
so in an ordinary terminal the block that changes minute by minute was the one pushed past the
right-hand edge — wrapped, or cut. With no run alive and nothing to update, nothing is printed at all
and the status line is two lines, exactly as it was.

It shows the live run — never the finished ones, which would occupy the line
forever — with the state as a symbol when things are fine and as a word when they are not:

| | |
|---|---|
| `bmad 7-4 ⏵ 47m (dev-running)` | running, 47 minutes in, currently in the dev phase — green |
| `bmad 7-4 ⏸ PAUSED: budget (review)` | paused, and **why**, and **where** — orange |
| `bmad 7-4 ⏵ 47m · stop after story` | a graceful stop is pending; it will finish this story first |
| `bmad 7-4 ⏵ 47m · 2 deferred` | two review findings have been set aside |
| `bmad 7-4 ✖ CRASH` | died on an error — red, and stays visible for 24 hours |
| `bmad 7-4 ✖ INTERRUPTED` | the state file says alive, but nothing is running it any more |
| `bmad 7-4 ⚒ MANUAL FIX: 3/8 patch applied · dm20 · 47m` | paused, but somebody is fixing it by hand — blue |

A run you stopped yourself stays silent: you already know.

**A paused run that somebody has taken in hand is not idle.** Whoever picks it up — you, or a
supervising session — drops a card at `.bmad-loop/supervisor/<run-id>/manual.json` in the project:

```json
{"owner": "dm20", "since": 1791800000, "updated": 1791803600, "step": "3/8 patch applied", "done": false}
```

The line then says `MANUAL FIX` with the card's `step` and `owner` instead of the pause reason.
A card not touched for 30 minutes gets `(stalled 45m)`; a card with `"waiting_for"` set says
`(waiting for YOU 45m)` instead — the opposite state: it needs you, not a rescue. `"done": true`
retires the card and the run reads as paused again.

**A run that is alive does not blink.** The line is drawn from a probe that asks `bmad-loop` what is
running, and the answer is cached for half a minute. When the probe itself fails — the machine is
saturated and `bmad-loop` does not answer in time, or the state file is caught mid-write — the
line keeps its last good reading instead of caching «no run» for a minute and making a live run
vanish from under you. Measured on a loaded machine before it was fixed: the block disappeared
for sixty seconds at a time while the run was fine.

It reads `--json`, which bmad-loop documents as its stable machine-readable contract, and it
handles the fact that `list` and `status` do not use the same vocabulary for the same run.

#### Updates available

The same line says when one of the two tools has a newer version published, and **only** then:

| | |
|---|---|
| `⬆ bmad-loop 0.11.1 → 0.12.0 (1 behind)` | with no run in flight, this is the whole line |
| `bmad 7-4 ⏵ 47m (dev) · ⬆ bmad-method 6.10.0 → 6.12.0 (2 behind)` | with a run, the notice joins it — never a fourth line |

Everything current means no line. That is the point of it.

Each notice reads *installed → newest*, and the figure in brackets is how many **final releases**
were published after yours, up to and including the newest. Prereleases are not counted:
bmad-method publishes about three of them for every release, and counting them would turn
"3 behind" into "40 behind". A project on a prerelease counts its own final release as one it
is missing. Until the helper below has fetched the list of releases once, the notice shows the
two versions without a count.

**The network is never on the drawing path.** A helper, `bmad-versions.sh`, fetches what is
*published* — bmad-loop's newest upstream release tag, and BMAD Method's npm `latest` and `next`,
plus the list of final releases of each, for the count —
detached, at most once every thirty minutes and only when its cache has aged past six hours. The
status line reads that small file and waits for nothing. If it is missing or empty, no update is
ever mentioned: the line hides rather than guesses.

What is *installed* is read live, at draw time, because it is local and free — so the notice
disappears the moment you upgrade, instead of lingering until the next fetch. The two tools are
read differently on purpose:

- **bmad-loop** has one version for the machine, taken from a directory name under `uv`'s tool
  tree — no process, no network. Installed another way, it falls back to the fetched file and may
  be a few hours behind.
- **BMAD Method** has **one version per project**, read from `_bmad/_config/manifest.yaml` by
  walking up from the session's directory. Two terminals can honestly disagree.

And it follows the **channel**: a project installed on a prerelease is compared against npm's
`next`, never against `latest`. Pointed at the wrong channel it would tell a `next` project, on
every redraw for ever, to move to a version that is not on its channel.

---

## It is also a sensor, not just a display

> **Treat this part as experimental.** It is useful, it is what the author uses daily, and it has
> been hardened against every failure found so far — but it is unlocked shell code writing plain
> files, read by whatever you point at it. Build a report on it; think hard before building
> something that spends money on it unsupervised.

Claude Code passes the usage numbers to the status line **and nowhere else**. Anything else on
your machine that wants to know how much quota is left — a nightly agent, a spend guard, a script
that decides whether to start one more job — has no way to find out.

So `—pacekeeper—>` writes what it learns to disk, atomically:

| File | What is in it |
|---|---|
| `~/.claude/quota-state` | `day_idx`, `balance`, `over`, `week_used_pct`, `week_days`, `ts`, and the paces and shares exactly as the line prints them (`five_pace_s`, `week_pace_s`, `week_pace_pp`, `day_share`, …: see `pacekeeper-quota --help`) |
| `~/.claude/rate-limits.json` | the freshest snapshot across all your open sessions |
| `~/.claude/rate-limits.d/<session>.json` | one file per session, so a conflict stays diagnosable |
| `~/.claude/context-usage/<session>.json` | context fill per session |
| `~/.claude/quota-readings.log` | one line for every NEW reading of the two counters, with machine, plan and deadlines — the history the other files do not keep (rotated past 2 MiB) |

**This is off unless you ask for it.** The installer asks, and the default answer is no: those
files carry paths, session identifiers and usage figures, and none of them is written until you
say yes.

**One file is written either way**, and it is fairer to name it than to let you find it:
`quota-origin` holds four numbers — when the weekly counter last restarted, which window that
was, the percentage seen then, and a timestamp. No paths, no session ids. It is not published
data, it is the only way the line can tell a shortened window from a full one, and without it the
headline feature silently reverts to assuming seven days.

Everything is created private to you (`0600`, inside `0700` directories).

**On the word "atomic", precisely.** Every file another tool can read — shared, per-session, all
of them — is written to a per-process temporary name and renamed into place, so a reader never
sees half of one. The shared file's whole read-compare-write is taken under a lock (an atomic
`mkdir`), so two status lines redrawing in the same instant cannot both decide they are the fresher
one.

The lock carries a token and a holder releases only its own. A lock left behind by a killed process
is taken over after a minute rather than waited for — a status line that stalls is worse than one
that skips a sample — and the token is what stops that takeover from eating itself, where the
process being taken over wakes up and deletes its successor's lock.

### Reading those numbers without getting them wrong

Do not parse `quota-state` by hand. It looks trivial and it has two traps that only show
themselves once they have cost you something — both of them measured, both of them on the author's
own machine, both of them written by someone who knew exactly how the file worked:

> **1. `week_days` is not always 7.** It is how many days your remaining 100% actually has to
> cover. After a mid-window reset that can be 2. A reader with 7 hardcoded computes a daily
> allowance three times too generous, and errs on the side of letting you spend.
>
> **2. `ts` has to be compared with the clock.** Nothing writes the file while every session is
> idle, so it can legitimately be old. A stale number read as current is the whole failure.

So the installer also puts down a reader that handles both:

```bash
$ pacekeeper-quota
day 1/2 · 2% of the week used · still 48.0% today · read 1s ago

$ pacekeeper-quota --json
{"ok":true,"day":1,"days":2,"used_pct":2,"balance":48.0,"over":false,"age_s":1,"five_pace_s":-3600,"five_pace_band":"G","week_pace_s":-41760,"week_pace_pp":-48.3,"week_pace_band":"Y","day_share":50.0,"week_span_s":172800,"week_end_ts":1796762967}
```

The fields after `age_s` are the figures the status line itself prints, rounded the way it
rounds them, so a dashboard that shows them agrees with the line to the digit. Each one is
`null` when the line has no such figure at that moment. `pacekeeper-quota --help` lists them all.

Exit status is `0` for a trustworthy reading and `2` for none — missing, incomplete or stale. It
deliberately has **no** exit status for "you have spent too much": what counts as too much is a
policy, and a policy belongs to you. [`examples/spend-guard.sh`](examples/spend-guard.sh) is one
written out in full, with its thresholds marked as the one part you should be editing.

Note that `balance` leaves the reader **already signed** — positive still spendable, negative
already borrowed. On disk it is stored unsigned with a separate `over` flag, which is one more
invitation to a bug that you do not need to accept.

---

## Configuration

Everything lives in `~/.claude/subscription.conf`, which the installer writes for you.

```ini
RENEWAL_DAY=3          # monthly renewal, the 3rd of each month
RENEWAL_TIME=15:41     # local time of the charge — optional, but it makes "today" precise
# RENEWAL=2027-03-14   # or a fixed date, with PERIOD=yearly if it recurs
# TIER=Max 5x          # override the plan name; normally it is read from your account
UI_LANG=auto           # en | it | fr | de | es | ja | zh | auto (from your locale) — the labels
PUBLISH_STATE=no       # yes = write the quota numbers to disk for other tools (see the sensor section)
# DISABLE=git,cache    # components to switch off: git, context, cache, plan, effort, auto,
#                      # cost, 5h, 7d, billing, bmad (or use ./install.sh --components)
# RESET_AT_RENEWAL=2027-03-14  # the weekly counter restarts at THAT renewal (a plan change)
# SESSION_JSON_DIR=~/.claude/state/session-json  # copy each session's input JSON there (off by default)
```

`SESSION_JSON_DIR` is for a tool that shows every open session somewhere else — a dashboard, a
Stream Deck page. On each redraw the JSON Claude Code hands the status line is written, whole, to
`<dir>/<session_id>.json`: it is the only place that carries the model and effort a session is
really using, including ones chosen with `/model` or `/effort` for that session alone. It is off
unless you set it, because the file holds paths, session ids and usage figures.

Every key is optional: with no file at all the line still draws, it just cannot know your renewal
date and assumes nothing about it.

**Languages.** The labels — and only the labels; every figure, glyph and colour is the same — come
in English, Italian, French, German, Spanish, Japanese and Chinese. `auto` reads the language tag
of your locale (`fr_CA` and `fr_FR` are both French; anything unknown is English), and
`CC_STATUSLINE_LANG=de` in the environment overrides the file for one session, which is the way to
try another language without editing anything. `LC_ALL=C` and `POSIX` name no language, so a shell
that exports them as a numeric-safety guard does not turn the line English: `LANG` decides. The decimal separator follows the language (`7,8%`
in the four European ones, `7.8%` elsewhere), and the day counter is a prefix or a suffix as the
language wants it: `d4/7`, `g4/7`, `4日目/7`, `第4天/7`.

### Finding your renewal date and time

**The date** is on your Claude.ai billing page: *Settings → Billing*. It shows the next renewal.

**The time** is not shown anywhere in the UI. On the account this was built against, the timestamp
on the **receipt email** has matched the charge time on every cycle — so that is where to look:
search your mail for `Claude` and `receipt`. That is an observation from one account, not a
documented guarantee; if the countdown flips at the wrong hour, this is the number to correct.

**Or let Claude Code find it for you.** The installer offers this, and you can also just paste
this into any Claude Code session:

```
Find my Claude.ai subscription renewal date and time. Check my most recent
Stripe receipt emails for Anthropic — the timestamp on the receipt is the
charge time. Then write RENEWAL_DAY and RENEWAL_TIME into
~/.claude/subscription.conf in HH:MM local time.
```

Without `RENEWAL_TIME` everything still works; the countdown just says "today" for the whole day
instead of switching over at the exact hour.

### A plan change restarts the weekly counter

Switching plan — up or down — sends the weekly counter back to zero at the billing instant, while
the weekly reset stays on its usual day and time. After it has happened the line notices by itself
(the counter drops, the window shortens, the day counter turns orange). What it cannot know is that
it is **going** to happen: until then it spreads your allowance over the full seven days, when it
only has to last until the renewal.

So, when you have scheduled a plan change, write the date of that renewal:

```ini
RESET_AT_RENEWAL=2026-10-15
```

From then on the week ends at that renewal (the hour comes from `RENEWAL_TIME`): `d3/5` instead of
`d3/7`, a day worth a fifth of the allowance instead of a seventh, and the countdown runs to the
renewal. After it, the week starts there. The line names one date and stops applying once that
week is over, so a forgotten one costs nothing the month after.

Why not simply assume every renewal restarts the counter: Anthropic does not say, and the one
report found of a renewal on the **same** plan says the counter carried on. Assuming it would make
the line hand out the whole allowance before the renewal and leave nothing for the days after it.

To settle it on your own account, look at `~/.claude/quota-readings.log` (written when publishing
is on) for the readings either side of a renewal on an unchanged plan: a weekly figure that falls
to a few percent at the renewal minute, with the same weekly deadline, is a restart.

---

## Tests

```sh
./tests/run.sh            # 320 cases, about a minute
./tests/run.sh --prove    # put 31 repaired defects back, one at a time, and watch it go red
```

Every case runs against a throwaway `$HOME` and a throwaway `TMPDIR`. Nothing here ever touches
the machine it runs on: this program *writes* while it runs, and a check that "only reads" once
destroyed a real quota record on the author's machine.

The suite covers the renewal countdown in twelve configurations, the `RENEWAL_TIME` grammar in
eleven (including a corrupt value planted directly in the cache, which is the only route by which
an unchecked time can still reach shell arithmetic), the percentage grammar in both directions,
the theoretical cost, what does and does not land on disk under each answer to the install
question, the mid-window restart with publishing both on and off, which line the bmad-loop run
lands on and whether it is printed at all, the daily yardstick in a full week, in a restarted
window and on a terminal too narrow to carry it, the labels in all seven languages and the locale
that picks each one, and the installer itself — installed, re-installed over
itself, uninstalled, and asked
to go back to a specific one of three installs that all happened inside the same second.

**`--prove` is not decoration.** Eight defects that were genuinely found and repaired here are put
back into a copy of the sources, one at a time, and the suite has to fail for each of them. Six
adversarial review passes read this program and missed five defects between them; every one of the
five was found the moment somebody *ran* it. Reading is not the filter.

---

## Design notes

A few rules the code follows, in case you want to change it.

**When a number could be wrong in two directions, be wrong on the strict side.** A quota display
that errs high releases the brake; one that errs low costs you a little work. Every fallback in
here — an unreadable cache TTL, a missing snapshot, a window that cannot be dated — resolves to
the conservative answer.

**Never show a placeholder where a value should be.** A block with nothing to say removes itself.
`pid ?` and `unknown` in a status line are worse than silence, because they get read as data.

**Pay for what changed, not for what might have.** The status line runs every few seconds. Git is
cached for seconds, the plan name for hours, the billing countdown until the moment it can change,
and the cache expiry until the transcript file is touched. What is left is shell arithmetic.

**The comments are the documentation.** Most of them record an actual defect, with the date it was
measured. They are long on purpose.

---

## About the name

The wordmark is `—pacekeeper—>`: a shaft on the left, an arrowhead on the right, and the word
run straight through the middle. It is **skewered**.

That is a small joke in Italian, and it is the author's: the GitHub handle `polloinfilzato` reads
*pollo* + *infilzato* — a skewered chicken. `—` + `—>` is the same skewer, drawn with two dashes and an arrowhead.

The repository itself is plain `pacekeeper`, because a directory called `--pacekeeper` breaks the
first command anyone runs on it:

```
$ rm -r --pacekeeper
rm: illegal option -- -
```

## License

MIT. See [LICENSE](LICENSE).
