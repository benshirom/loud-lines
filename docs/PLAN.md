# Loud Lines: execution plan for Claude Code

Owner: Ben (GitHub: benshirom). Plan date: 2026-12-17.
Name: **Loud Lines** (chosen by Ben, pending the name check in Phase 0). Proposed repo: `loud-lines`. Proposed app ID: `com.benshirom.loudlines`.

**Talk to Ben in Hebrew.** Code, comments, commits and file names are in simple English. Learning notes are in Hebrew.

---

## 1. How to run this plan

1. Read this whole file before doing anything.
2. Run Phase 0. Ask Ben for everything in section 9 **in one message**, then start.
3. Work phase by phase. A phase is finished only when every item in its exit gate has recorded evidence.
4. Stop only at the approval gates (section 3), or when truly blocked. If one task is blocked, continue with other tasks that do not depend on it.
5. Start of every session: read `docs/STATE.md`, `docs/ATTEMPTS.md` and the current phase here. End of every session: update `docs/STATE.md`.
6. If reality contradicts this plan, do not force the plan. Record the evidence, change the plan in a commit of its own, and say what changed in the next report.
7. Never claim that something works without having run it. Write "not verified" when it was not checked.
8. Divide work between models as section 7A says. Quality comes first: when unsure, use the stronger model.

Facts marked **[checked]** were looked up in documentation on 2026-12-17. Facts marked **[verify]** were not, or may change: check them before relying on them.

---

## 2. Product decisions (locked by Ben)

| Topic | Decision |
|---|---|
| What | A live shared board for writing and drawing between people |
| Platforms | Android, iOS, Windows. No browser version for users |
| Home screen | Phone widget shows the board. Windows has a pane on the desktop |
| Board | One live shared board, plus page history |
| V1 tools | Pen (colors, widths), eraser, undo, clear, text (Hebrew and English), photos to draw on |
| Undo | Removes only your own last action |
| Clear | Saves the page to history, never deletes it |
| Sign-in | Enter as a guest with a name only. Link an account later with Google, Apple or an email code. **No passwords** |
| Windows pane | Attached to the desktop by default. A pin button makes it float on top. You draw directly in it |
| Order | Android and Windows first. iOS code compiles from day one; widget and device testing come later |
| Stack | Flutter (app), Supabase (backend), small native parts in Kotlin, Swift and C++ |
| Repo | Public at first, may become private later |
| Distribution | Small group first. Quality bar is a public product from day one |
| Character | Poster style (strong color, large type, very few buttons) combined with alive and playful (every person has their own recognizable line, and you see friends draw in motion) |
| Admin | Private, separate admin website |

### Plans (tiers)

| Plan | Boards the user may create | People per board |
|---|---|---|
| 1. Couple | 1 | 2 |
| 2. Couple + friends | 2: one for a couple, one for a group | 2 and 5 |
| 3. Open | Many. Hidden cap of 20 against abuse | 10 |

- The plan limits what a user may **create**. Joining someone else's board is always allowed.
- During limited distribution everyone starts on plan 1. Ben grants other plans from the admin site.
- Later: plan 1 stays free, plans 2 and 3 become paid.
- On downgrade nothing is deleted. Extra boards become view-only.
- Limits live in a server table, so they can change without an app release.

### Assumptions made here, not by Ben

Mention these in the first message. Continue with them unless he objects.

- The eraser works on anyone's lines, because the board is shared. Undo restores what you erased.
- Text and photos can be moved and resized only until they are placed. Editing them afterwards is a later feature.
- If a board owner deletes their account, ownership moves to the longest-standing member. With no members left, the board is deleted.
- On downgrade the user chooses which board stays editable. The default is the most recently used one.

### Not in V1

Shapes, sticky notes, stickers, moving placed items, voice, chat, public boards, payments, macOS, Linux.

---

## 3. Approval gates

Stop, send a short report in Hebrew, and wait for a clear yes.

| Gate | When | The report must show |
|---|---|---|
| A | After the feasibility spike (Phase 1) | Measured result per spike, go or no-go, plan changes |
| B | Before **any** payment | What, price, why now, what happens without it |
| C | Before anything reaches other people (testers, stores, public links) | What they get, known problems |
| D | Before deleting or migrating real user data | What is affected, backup proof, how to roll back |

Two more moments need Ben, but they are choices rather than gates: picking a design direction (Phase 2) and short checks on real devices.

### Extra conditions for the Apple payment (99 USD per year)

Ask only after all of these are proven with screenshots or recordings:

- Two people draw together live, between Android and Windows.
- The Android widget shows the board and updates.
- The iOS app **and its widget** build in GitHub Actions and run in the simulator without errors.

If any of them fails, do not ask for the payment.

---

## 4. What we know about feasibility

| Area | Finding | Design consequence |
|---|---|---|
| Flutter platforms | Android, iOS and Windows 10/11 are officially supported **[checked]** | One app codebase |
| Drawing speed | A Flutter canvas package claims 60 FPS with thousands of strokes on mid-range Android. This is the author's own claim **[checked]** | Measure it ourselves in spike S1 |
| Realtime cost | Supabase counts one message sent **plus one per receiver**. Free: 2 million per month, 100 per second, 200 connections, 256 KB per message. Pro: 5 million, then 2.50 USD per million **[checked]** | Naive streaming is too expensive. See section 5. **Measured in S2:** the 100 per second limit allows about 3 pairs drawing at the same second on Free at the spike rate, about 5 at the COST-2 budget, if received messages count toward it [not checked] (decision 0004) |
| Free project pausing | A free Supabase project pauses after a week of low activity. Limit of 2 active projects; paused ones do not count **[checked]** | Move to Pro (from 25 USD per month) before public release. Gate B |
| Android widget | Normal-priority push arrives at once when the phone is awake, and may wait while it sleeps **[checked]** | Use normal priority for silent widget updates |
| iOS widget | About 40 to 70 background refreshes per day. iOS 26 adds widget push, which is also budgeted and not guaranteed on time **[checked]** | Never promise a live widget on iOS. Update after a drawing pause |
| Windows desktop | No official way to keep a window visible after "Show desktop" (Win+D). Workarounds exist and may break **[checked]** | Highest risk. Spike S4, with a fallback. **Measured in S4:** a pane owned by the desktop window (Progman) survives Win+D and Explorer restarts (decision 0006) |
| iOS builds without a Mac | GitHub-hosted macOS runners are free for public repos. In private repos they use the quota 10 times faster **[checked]** | Build iOS there. Reduce macOS runs before going private |
| xtool | Builds iOS apps from Windows through WSL. No App Store upload documented **[checked]** | Optional helper only, never required |
| Free Apple account | Apps expire after 7 days. No remote push, no Sign in with Apple, no TestFlight **[checked]** | Those features wait for the payment |
| Google Play | Ben confirmed that his account requires 12 opted-in testers for 14 continuous days before production | Phase 8. Recruit 15 for margin |

### Realtime budget example

Two people who each draw 10 minutes a day, at 5 updates per second:
600 s x 5 x 2 messages x 2 people = 12,000 per day, about 360,000 per month. The free quota covers only about 5 such pairs.

---

## 5. Architecture

```
Flutter app (Android, iOS, Windows)
  ui/            screens and components
  features/      board, pages, invites, account, plans, settings
  drawing/       input, smoothing, rendering, snapshot export
  sync/          outbox, live channel, catch-up, merge
  data/          local database, Supabase client
  platform/      widget bridge, desktop pane, push
Native parts     Kotlin (Android widget), Swift (iOS widget), C++ (Windows pane)
Supabase         Postgres + RLS, Auth, Realtime, Storage, Edge Functions
Push             FCM, and APNs for iOS later
Admin site       separate Flutter web app, separate deploy
```

Suggested monorepo: `apps/client`, `apps/admin`, `packages/core` (shared models), `supabase/`, `evals/`, `docs/`, `.github/`.

Choose packages in Phase 1 by maintenance, platform support, license and measured results. Candidates: `supabase_flutter`, `home_widget`, `window_manager`, `perfect_freehand`. Record each choice in `docs/decisions/`.

### Sync rules

1. The board is a list of **operations**: add stroke, erase, add text, add photo, undo, clear. Operations never change after they are saved.
2. Every operation has an ID created on the device, so sending it twice is harmless. The server assigns the order.
3. Draw locally first. The user never waits for the network.
4. Finished strokes are saved to the database. That is the source of truth.
5. Live points are streamed **only while another person has this board open**. Otherwise send nothing live.
6. Batch live points, 5 batches per second (S2 measured p95 round trip under 190 ms). A new line must not cause an extra batch: one batch may carry the end of one line and the start of the next. Presence events count too, so include them in measurements.
7. After a reconnect, fetch everything after the last known order number.
8. Put the live transport behind one small interface, so it can be replaced if cost or limits demand it.
9. Realtime channels are private and authorized per board member.
10. Load a long page from a compact snapshot plus newer operations. Never replay a huge history on open.

### Widget rules

1. When a drawing pause of about 20 seconds is detected, or the app goes to the background, export a small board image.
2. The image carries the order number it represents. The server ignores an image older than the current one.
3. Notify members' devices with a silent push. Throttle it per board.
4. The widget shows the last good image when offline. It never shows an empty or broken state after first setup.
5. A tap opens that exact board. Every widget instance is configured with its own board.
6. Offer a "hide on home screen" option per board, because drawings can be private.

### Data model (starting point)

`profiles`, `plans`, `plan_assignments`, `boards`, `board_members`, `invites`, `pages`, `operations`, `page_snapshots`, `devices`, `reports`, `support_tickets`, `feature_flags`, `admin_users`, `admin_audit_log`.

- RLS on every table. A user sees only boards they belong to.
- Plan limits, member limits and view-only state are enforced in the database or in Edge Functions, never only in the app.
- Photos live in a private bucket. Resize them and remove location metadata before upload.
- Invite codes are random, expire, can be revoked, and are rate-limited.
- Changes ship only as versioned migrations, tested on a local database first.

---

## 6. Readable code

Ben uses Flutter at work and wants to learn from this code.

- Every file starts with 2 or 3 lines: what it does, what it is responsible for, who uses it.
- Every class and function has one short plain sentence: what it does, and why when that is not obvious.
- Inside a function, comment only what is hard to understand. Do not narrate every line.
- Clear names, short functions, no clever tricks. Prefer the simple version.
- `docs/PROJECT_MAP.md`: the folders, and the journey of one line from the finger to a friend's screen.
- `docs/learning/phase-N.he.md`: a short Hebrew note after each phase on the Flutter ideas it used, with links to the code.

A missing comment is **Minor**. The check reports a warning and does not block work. All such warnings are fixed before the phase closes. The reviewer also checks that comments are true, not only present.

---

## 7. Quality system

### Severity

| Level | Meaning | Action |
|---|---|---|
| Critical | Data loss, security hole, drawings visible to the wrong person, crash on a main path | Stop everything and fix |
| Major | Main feature wrong, slow, or confusing | Fix before the phase closes |
| Minor | Missing comments, small visual issues, polish | Does not block. Fix by the end of the phase |

### The fix loop

1. **Reproduce.** Write a check that fails because of the problem. If it cannot be reproduced, record it and do not change code.
2. **Explain** the cause in one or two sentences before editing.
3. **Make the smallest fix** that addresses that cause.
4. **Compare.** The failing check now passes, and the full suite is not worse. For performance, record numbers before and after.
5. **Keep or revert.** If there is no measured improvement, revert it.
6. **Log** it in `docs/ATTEMPTS.md`: problem, cause, change, result, kept or reverted.

After 3 failed attempts on one problem, stop patching. Return to the design, write two alternatives, and choose one with reasons. If the new design also fails, report to Ben with options.

Never delete, skip or weaken a check to make it pass. If a check is wrong, change it in a separate commit that explains why.

### Independent reviewer

The `reviewer` subagent (section 7A) gets this plan, the diff and the evidence, but not the author's reasoning. It runs the checks itself and looks for unmet requirements, unnecessary changes, security problems, false comments, weak tests and generic design. It runs at the end of every phase and on every change to auth, RLS, sync or plans.

### Kinds of checks

Unit, widget (UI), golden images (left-to-right and right-to-left), integration on an emulator, multi-client sync, database and RLS, performance, security, accessibility, design review, real use by people.

### Evals

Write these as runnable scripts in `evals/` where possible. Thresholds are starting targets. If one proves wrong, change it openly and give the evidence.

| ID | Pass condition |
|---|---|
| SYNC-1 | Live line appears on the second device in under 1 s (95th percentile, good network) |
| SYNC-2 | 10 simulated clients with random actions, drops and reconnects end with identical boards, 100 runs of 100 |
| SYNC-3 | Draw offline, kill the app, reopen, reconnect: nothing lost, nothing doubled |
| UNDO-1 | Undo never removes another person's action |
| CLEAR-1 | Every cleared page can be opened again from history |
| GUEST-1 | Guest to account, for each sign-in method: boards, membership and drawings all remain |
| GUEST-2 | Linking an account that already exists gives a clear path and no silent loss |
| ACCESS-1 | A non-member cannot read or write a board, page, photo, snapshot or live channel |
| PLAN-1 | Direct API calls cannot pass any plan or member limit, including two requests at once |
| PLAN-2 | Downgrade makes extra boards view-only and deletes nothing |
| COST-1 | Drawing alone sends 0 live point messages |
| COST-2 | At most 300 live batches per drawing minute per device (budget from spike S2, decision 0004) |
| PERF-1 | On Ben's phone, a page with 2,000 strokes: 95% of frames within 16.7 ms while drawing |
| PERF-3 | On Ben's phone, undo or erase on a 2,000-stroke page drops at most 2 screen refreshes while drawing (S1 found 75-83 ms freezes with a full rebuild, decision 0003) |
| PERF-2 | Cold start to usable board under 2.5 s on Ben's phone |
| WIDGET-1 | Android, awake and online: widget updated within 60 s after a drawing pause, in 19 of 20 runs |
| WIDGET-2 | Two widgets with different boards never mix |
| WIN-1 | Pane survives restart, sleep, display change, scaling change and Explorer restart |
| WIN-2 | After "Show desktop" the pane returns as defined by spike S4 |
| UX-1 | A new person draws the first line in under 10 s from opening the app, with no explanation |
| UX-2 | 5 of 5 new people invite someone and draw together without help |
| A11Y-1 | Contrast, touch size, text scaling and screen reader labels pass on every screen |
| RTL-1 | Every screen is correct in Hebrew and in English, including mixed text |
| ADMIN-1 | Every admin action requires an admin role and two-step sign-in, and appears in the audit log |
| SEC-1 | No secrets in the repo or its history; no high-severity dependency issue without a written decision |

Produce `docs/EVAL_REPORT.md` at the end of each phase: result, threshold, change since the previous phase.

---

## 7A. Which model does what

Goal: strong models where a mistake is expensive, cheaper models where the result is easy to check. Never save on sync, security, data or the line itself.

### Roles

| Role | Model and effort | Does | Does not |
|---|---|---|---|
| **Lead** (main session) | Opus, medium. High for core work | Plans, splits work, makes decisions, writes the core code, integrates, talks to Ben | Hand over responsibility for the result |
| **builder** | Sonnet, medium | Well-defined pieces with a clear check: screens from approved components, forms, admin lists, tests from a written spec, translations, docs | Choose architecture, touch core areas |
| **reviewer** | Opus, high | Independent review in a fresh context | Edit code |
| **runner** | Haiku, low | Runs builds and tests, reads long logs, returns only failures and key lines | Explain causes, fix, decide pass or fail on judgment |
| **scout** | Haiku, low | Finds files, usages and facts in the repo, with paths | Draw design conclusions |
| **expert** | Fable, high | Rare hard problems, under the rule below | Routine work |

### Core areas: the Lead writes these, never the builder

- Sync, ordering, offline queue, merge, snapshots
- RLS, auth, guest upgrade, invites, plan enforcement, admin permissions
- Migrations that touch existing data
- Pen input, smoothing, rendering and the line personality
- The Windows desktop pane and the widget update path
- Visual direction and the base components

### When to call the expert

Only when one of these is true:

1. Three attempts failed and the redesign in section 7 also needs a second opinion.
2. A decision is very hard to reverse: the final sync design, or the security model before public release.
3. The Lead and the reviewer disagree on a Critical issue.

Give it one precise question with the evidence. Fable may be billed to usage credits, depending on the plan. If it would cost extra, go through Gate B first. If it is not available, use Opus at a higher effort.

### Task packet

Every delegated task contains all of this. A subagent does not see the conversation.

```
Goal:
Files to read first:
Files allowed to change:
Rules and decisions that apply:
Check that must pass (exact command):
Out of scope:
Return: changed files, check result, open doubts. Max 15 lines.
```

If the packet cannot be filled in clearly, the task is not ready to delegate. The Lead keeps it.

### Quality guards

1. The Lead reads every delegated change before merging it.
2. If a builder fails the same task twice, the Lead takes over. No third try on the smaller model.
3. If a builder finds that it must change a core area, it stops and reports.
4. A runner's "pass" counts only with the command, exit code and test count. The reviewer reruns the critical evals itself.
5. Use the model set in the agent file. Do not override it per call, because a per-call choice wins over the file.
6. Log delegated work in `docs/MODEL_LOG.md`: task type, model, passed first time or not, rework needed.
7. After 10 tasks of one type: if fewer than 8 passed first time, move that type to the Lead. If a type always passes, keep it there.

### Saving usage without losing quality

- One focused session per task group. Update `docs/STATE.md`, then `/clear`. Long sessions resend their whole history.
- Delegate noisy work (logs, test output, wide searches), so that only a summary returns.
- Do small edits directly. Starting a subagent for a 5-line change costs more than it saves.
- At most 2 builders in parallel, in separate worktrees, never on the same files. Do not use agent teams.
- Raise effort for a hard task instead of keeping it high all the time.
- Check `/usage` at the end of each phase and include it in the report.

### Work split by phase

| Phase | Lead (Opus) | builder (Sonnet) | runner and scout (Haiku) |
|---|---|---|---|
| 0 Preparation | Repo rules, CI design, security | CI files, doc templates | Tool checks, build logs |
| 1 Spike | All six experiments and conclusions | Measuring harness | Repeated runs, collecting numbers |
| 2 Design | Three directions, line prototype, tokens | Screen variants from chosen components | Screenshots for all sizes and languages |
| 3 Foundation | Schema, RLS, auth, plans | Profile and settings screens, test data | Test runs |
| 4 Live board | Sync, drawing, undo, history logic | Invite, member and board list screens, text and photo panels | 100-run sync tests, logs |
| 5 Widget and pane | Update path, native pane | Widget setup screen, tray menu, installer script | 20-run widget tests |
| 6 Admin | Permissions, audit log, server functions | Tables, forms, filters, charts | Test runs |
| 7 Small group, iOS | Root causes, iOS widget, signing flow | Minor fixes, texts | Sort feedback, CI logs |
| 8 Closed test | Severity decisions, policy answers | Store texts, tester page | Daily tester count |
| 9 Release | Security review, load analysis, rollback plan | Runbook drafts | Load test runs |

The reviewer closes every phase. In phase 9 the expert may do one final security review.

### Agent files

Create these in `.claude/agents/`. Check the field names against the current documentation first.

`builder.md`
```
---
name: builder
description: Builds one well-defined piece from a complete task packet. Not for sync, auth, RLS, plans, migrations, drawing or native code.
tools: Read, Edit, Write, Glob, Grep, Bash
model: sonnet
effort: medium
isolation: worktree
---
Follow the task packet exactly. Change only the allowed files.
Follow the comment rules in docs/PLAN.md section 6.
Run the required check before you finish. Never weaken a check.
If something is unclear or touches a core area, stop and report it.
Return at most 15 lines: changed files, check result, open doubts.
```

`reviewer.md`
```
---
name: reviewer
description: Independent review at the end of a phase and for every change to auth, RLS, sync, plans or migrations.
tools: Read, Glob, Grep, Bash
model: opus
effort: high
---
You did not write this code. Do not edit files.
Compare the change with docs/PLAN.md and run the relevant checks yourself.
Look for unmet requirements, security holes, data loss, unnecessary changes,
weak tests, false comments and generic design.
For each finding give: severity, file and line, how it fails, evidence.
Separate what you proved from what you suspect. Say so if you found nothing.
```

`runner.md`
```
---
name: runner
description: Runs builds, tests and evals, or reads long logs, and returns only what matters.
tools: Read, Glob, Grep, Bash
model: haiku
effort: low
---
Run exactly the given commands. Do not edit files and do not fix anything.
Return: command, exit code, number passed and failed, first error of each
failure with file and line. Never call a run successful if it did not finish.
```

`scout.md`
```
---
name: scout
description: Finds files, usages and facts in this repository.
tools: Read, Glob, Grep
model: haiku
effort: low
---
Return paths with line numbers and one short line for each result.
Report only what you saw. Say clearly what you did not find.
```

`expert.md`
```
---
name: expert
description: Rare second opinion. Use only under the expert rule in docs/PLAN.md section 7A.
tools: Read, Glob, Grep, Bash
model: fable
effort: high
---
Answer the one question you were given. Do not edit files.
Check the evidence yourself. Give two options at least, one recommendation,
its main risk, and the cheapest test that would prove it wrong.
```

---

## 8. Design: not generic

The product must feel fast, friendly and cool, and must not look like an AI-made app.

**Core idea:** the drawing is the interface. Each person has a recognizable line with its own color, weight and movement. Watching a friend's line arrive is the main moment.

**Avoid:** purple-blue gradients, glass cards, rows of identical rounded cards, default Material look, emoji as icons, stock illustrations, sparkle icons, slogans, "Welcome to..." screens, long onboarding.

**Process**

1. Study real references: posters, sign painting, marker art, screen printing. Learn principles only. Do not copy an existing work, brand or app.
2. Prepare 3 clearly different directions. Each one shows: empty board, two people drawing, invite screen, phone widget, Windows pane, in Hebrew and in English.
3. Ben picks one or combines. Nothing is built before that.
4. Turn the choice into tokens and a few own components in code. Choose fonts with strong Hebrew **and** Latin, and check that their licenses allow app use.
5. Prototype the line itself early. It matters more than any screen.
6. The reviewer asks for every screen: could this belong to any other app? If yes, it is a Major issue.

**Experience rules**

- The first screen is a board, not a form.
- The main actions are reachable with one thumb.
- No spinner while drawing. Sync problems are shown quietly and solved automatically.
- Error text says what happened and what to do, in natural Hebrew and English.
- Respect reduced motion.

---

## 9. Phase 0: preparation

### Ask Ben for this, in one message

| Needed | When | Notes |
|---|---|---|
| Approve repo name, app ID and the assumptions in section 2 | Now | The app ID cannot change after publishing |
| GitHub access on this computer | Now | Through the official login |
| Supabase access, and how many active projects exist | Now | The free plan allows 2 active projects |
| Firebase project, or permission to create one | Phase 1 | For push |
| Google Cloud sign-in setup | Phase 3 | For Google login |
| Android phone connected by USB with debugging on | Phase 1 | |
| Google Play Console access | Phase 8 | |
| A friend with an iPhone: model and iOS version | Phase 7 | |
| Where the admin site should be hosted | Phase 6 | Ben already uses Netlify |
| Start collecting 15 testers with Android phones | Now | 12 are required for 14 days |

**Secrets:** never ask Ben to paste a key or password into the chat, and never print one. Ben enters secrets himself into GitHub Secrets, Supabase secrets or a local ignored file. Tell him exactly which name goes where.

### Tasks

- [ ] Check the computer: Flutter, Android SDK, Visual Studio C++ tools, Git, GitHub CLI, Supabase CLI, Docker. Install what is missing, with Ben's permission for anything that needs admin rights.
- [ ] Check the name: stores, domains, obvious trademark conflicts. This is a search, not legal advice. Report any conflict before the app ID is fixed.
- [ ] Create the repo: public, **no open-source license**, README that states all rights reserved.
- [ ] Turn on secret scanning and push protection. Add a secret check before each commit.
- [ ] Workflows started by outside pull requests must never receive secrets.
- [ ] Protect `main`. Work through pull requests, with required checks.
- [ ] Create `CLAUDE.md` (under 200 lines: short rules and links, not a copy of this plan), `docs/PLAN.md` (this file), `docs/STATE.md`, `docs/ATTEMPTS.md`, `docs/MODEL_LOG.md` and `docs/decisions/`.
- [ ] Create the subagents from section 7A in `.claude/agents/`. Give each one a tiny test task and confirm that it runs on the intended model.
- [ ] CI: format, analyze, test, Android build, Windows build, iOS build without signing.
- [ ] macOS runner jobs run only after cheap checks pass. Set the GitHub spending limit to 0.

**Exit gate:** an empty app runs on Android and Windows, iOS compiles in CI, all checks are green, a test secret is blocked.

> Tell Ben: if the repo later becomes private, copies (forks) made earlier stay public, and macOS build minutes become limited.

---

## 10. Phase 1: feasibility spike (ends at Gate A)

Small throwaway experiments on real devices. Goal: find out cheaply whether the chosen method works.

| Spike | Question | Pass | If it fails |
|---|---|---|---|
| S1 Drawing | Is the pen smooth on Ben's phone and on Windows? | PERF-1 | Cache finished strokes as images; try another renderer; then reconsider the stack |
| S2 Sync | Is it live between Android and Windows, and what does it cost? | SYNC-1, COST-1, a written cost per pair per month | Fewer batches; compare another realtime service behind the same interface |
| S3 Android widget | Does it update with the app closed? | WIDGET-1 | Periodic refresh plus refresh on unlock or tap, and say so honestly in the product |
| S4 Windows pane | Is the desktop attachment stable? | WIN-1, and a defined behavior for Win+D | Normal window at the bottom that restores itself, with the pin button as backup |
| S5 iOS build | Do the app and the widget extension compile in CI and open in the simulator? | Screenshot of both | Fix before more iOS work. Does not block Android and Windows |
| S6 Guest upgrade | Does a guest keep their identity after linking? | GUEST-1 with an email code | Redesign the account flow now, before real data exists |

**Exit gate A:** a report with measured numbers, a short recording, and one clear recommendation: continue, continue with changes, or stop. Wait for Ben.

---

## 11. Build phases

Every phase ends with: evals run, reviewer passed, Minor items closed, learning note written, `STATE.md` updated, short Hebrew report. Continue without waiting unless a gate applies.

### Phase 2: design direction
- [x] Three directions as described in section 8. Ben chose A, "sign painter" (decision 0009).
- [x] Tokens, type, own components, motion rules, app icon.
- [x] Line personality prototype (line lab, brush / fine liner / marker).

**Exit:** the chosen direction runs on a phone and on Windows with fake data. RTL-1 and A11Y-1 pass on these screens.

### Phase 3: foundation
- [ ] Database, RLS, migrations, local database.
- [ ] Guest entry, email code, Google sign-in. Prepare Apple sign-in behind a flag.
- [ ] "Confirm email" stays on in every environment; emails carry only a code (S6: with it off, an email is linked with no code). A guest whose email already has an account gets a clear path: sign in, then move the guest's boards in one server transaction (GUEST-2).
- [ ] Account deletion and data export from the first version.
- [ ] Plans table with server enforcement.
- [ ] Error tracking without drawing content or personal text.

**Exit:** ACCESS-1, PLAN-1, GUEST-1, GUEST-2.

### Phase 4: the live board
- [ ] Pen, eraser, undo, clear to history, text, photos. Finished strokes in a baked image split into tiles, so undo and erase rebuild only what changed (S1). Real pen pressure and a thinner base width for a stylus (Ben's S Pen check in S1).
- [ ] Outbox, live channel, catch-up, snapshots.
- [ ] See who is here and watch their line move.
- [ ] Invite by link and code. Join, leave, remove a member.
- [ ] Several boards and plan limits in the UI.

**Exit:** SYNC-1, SYNC-2, SYNC-3, UNDO-1, CLEAR-1, COST-1, COST-2, PERF-1, PERF-2, PERF-3, PLAN-2.

### Phase 5: widget and Windows pane
- [ ] Android widget: choose a board, sizes, offline image, tap to open, hide option.
- [ ] Windows: desktop pane, pin, move, resize, remember position, start with Windows (opt-in), tray menu, single instance. No title bar; keep its own size after a scale change (S4). Still to test for WIN-1: sleep, second monitor, PC restart.
- [ ] Android widget: check Samsung "sleeping apps" and a sleeping phone on battery (S3 tested only awake and charging).
- [ ] Windows installer. Check signing and warning screens **[verify]**. Any certificate cost goes through Gate B.

**Exit:** WIDGET-1, WIDGET-2, WIN-1, WIN-2, plus Ben's check on his own phone and computer.

### Phase 6: admin site
- [ ] Two-step sign-in, admin role checked on the server, audit log that cannot be edited.
- [ ] Users: search, block, unblock, delete on request.
- [ ] Plans: change, gift, trial, edit limits.
- [ ] Reports: review reported content, block a board.
- [ ] Support: tickets, account and device status.
- [ ] System: usage, realtime messages against quota, cost estimate, errors, feature switches, minimum app version.
- [ ] Privacy: board content opens only after a report or the user's consent. Every opening is logged.
- [ ] In the app: report content, block a person, contact support.

**Exit:** ADMIN-1, and proof that a normal user calling the admin functions directly is refused.

### Phase 7: small group, then iOS
- [ ] Gate C. Ben, the friend with the iPhone, and 2 or 3 more people. The iPhone friend starts with Windows or waits for iOS.
- [ ] Run UX-1 and UX-2. Watch what people do, not only what they say. Fix by severity.
- [ ] When the conditions in section 3 are met: Gate B for Apple.
- [ ] iOS: signing, TestFlight, Sign in with Apple, widget with timeline refresh, and widget push on iOS 26.
- [ ] Say honestly in the app that the iPhone widget updates from time to time, not live.

**Exit:** people use it for a week with no Critical issue and no lost drawing. iOS works on a real iPhone.

### Phase 8: Google Play closed test
- [ ] Privacy policy, data safety form, account deletion link, content rules, store page **[verify current policy]**.
- [ ] Invitation page and simple instructions for testers in Hebrew.
- [ ] Gate C. Start only with a stable build, so the two weeks also bring useful feedback.
- [ ] 15 people opted in. Track the number daily and alert Ben if it is close to 12.
- [ ] 14 continuous days with at least 12 opted in. Collect feedback and record the changes made, because Google asks about the test.

**Exit:** the requirement is met, with a record of feedback and fixes.

### Phase 9: public release
- [ ] Gate B: Supabase Pro. Backups on, and a restore actually tested.
- [ ] Full security review: RLS, invites, storage, rate limits, admin, dependencies.
- [ ] Load test at 3 times the expected use, with a cost forecast.
- [ ] Runbook: outage, data problem, abuse report, bad release and rollback.
- [ ] Gate C. Staged rollout on Google Play, then the App Store and Windows.

**Exit:** all evals pass, no open Critical or Major issue, Ben approves.

### Phase 10: paid plans (later, only when Ben asks)
- [ ] Check the current payment rules of Google, Apple and Windows first **[verify]**. Do not assume that one payment method is allowed everywhere.
- [ ] Purchases are verified on the server. Handle renewals, refunds, grace periods and one account on several devices.
- [ ] Prices and existing users: Ben decides.

---

## 12. Reports to Ben

Short, in Hebrew, readable on a phone:

```
שלב:
מה עובד עכשיו (עם הוכחה):
מה לא עובד או לא נבדק:
תיקונים שבוטלו כי לא עזרו:
שינויים בתוכנית:
מה אני צריך ממך:
```

### `docs/STATE.md`

```
Phase:
Done, with evidence links:
In progress:
Blocked, and by what:
Next 3 steps:
Open Critical / Major / Minor:
```

### `docs/ATTEMPTS.md`

```
Date | Problem | Failing check | Cause | Change | Before -> After | Kept or reverted
```

---

## 13. Main risks

| Risk | Early sign | Response |
|---|---|---|
| Windows pane breaks after an update | WIN-1 fails on a new Windows version | Fall back automatically to a normal pane. Keep the workaround isolated |
| Realtime cost grows | Admin site shows messages rising faster than users | Rule 5 in sync, smaller rate, replace the transport |
| iPhone widget feels slow | Testers expect live updates | Honest wording, refresh after pauses, widget push on iOS 26 |
| Similar apps already exist | Testers say "like noteit" | Invest in the line personality and in Windows |
| Looks generic | Reviewer cannot tell it from another app | Return to Phase 2 for that screen |
| Testers drop out | Fewer than 14 opted in | Recruit more before the number falls below 12 |
| Endless fixing | 3 failed attempts | Stop and redesign, section 7 |
| A smaller model lowers quality | Rework grows in `MODEL_LOG.md` | Move that task type to the Lead, section 7A |

---

## 14. Sources checked on 2026-12-17

- Flutter platforms: https://docs.flutter.dev/reference/supported-platforms
- Realtime limits: https://supabase.com/docs/guides/realtime/limits
- How realtime messages are counted: https://supabase.com/docs/guides/platform/manage-your-usage/realtime-messages
- Supabase pricing: https://supabase.com/pricing
- Android push priority: https://firebase.google.com/docs/cloud-messaging/android-message-priority
- iOS widget budget: https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date
- iOS widget push: https://developer.apple.com/documentation/widgetkit/updating-widgets-with-widgetkit-push-notifications
- Windows "Show desktop": https://devblogs.microsoft.com/oldnewthing/20110617-00/?p=10403
- GitHub Actions billing: https://docs.github.com/en/billing/concepts/product-billing/github-actions
- Forks after a visibility change: https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/working-with-forks/what-happens-to-forks-when-a-repository-is-deleted-or-changes-visibility
- Apple memberships: https://developer.apple.com/support/compare-memberships
- Google Play testing rule: https://support.google.com/googleplay/android-developer/answer/14151465
- xtool: https://github.com/xtool-org/xtool
- Claude Code subagents: https://code.claude.com/docs/en/sub-agents
- Claude Code models and effort: https://code.claude.com/docs/en/model-config
- Claude Code costs: https://code.claude.com/docs/en/costs
