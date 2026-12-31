---
name: release
description: Make a new OnzeMenu release (merge plasma6-port into main, bump versions, test, tag, build the .plasmoid files, write release notes, scan for personal information, push). Use when the user asks for a release, a new version, a version tag or release packages, and to check a published release.
---

# Releasing OnzeMenu

`.claude/scripts/oz-release.py` does the mechanical work; its header lists the commands. You do
the parts that need judgement: reading the commits, writing the notes, and asking the user.

Each release has two builds: `vX.YY` from `plasma6-port` (which `main` is fast-forwarded to), and
`vX.YY-enhanced` from `enhancements`. Packages and notes go to `../OnzeMenu-releases/`, outside
the repo.

## 1. See what would be released

```bash
.claude/scripts/oz-release.py status
```
- Fix anything it reports as `blocked`. Don't stash or commit the user's uncommitted work without
  asking.
- "not on enhancements": a `plasma6-port` fix with no commit of the same subject there. Check
  whether it still needs a cherry-pick.
- `package/MODIFICATIONS` must describe every change to `package/`, with its month (GPL-2 §2a asks
  for dates). If changes were made in a later month than the headings and "Modified by" lines
  say, add the new month.
- If the user gave no version number, propose the next one.

## 2. Check for personal information

Pushed commits are public for good, so this comes before any push, for **every commit between the
previous version and the new one, on both branches**. Do both parts:

1. Run `.claude/scripts/oz-release.py scan`. It checks commit messages, authors, file names and
   every added line, including lines a later commit removed. It compares them with this machine's
   real values, read at run time.
2. Read the commits yourself. A pattern can't recognise a sentence that describes the user's setup:
   ```bash
   git log -p vPREV..plasma6-port
   git log -p vPREV-enhanced..enhancements
   ```

**Never allowed:**
- names or contents of SSH and other security keys, tokens, passwords;
- environment variables from the user's machine, and their values;
- the computer's login name, and paths that contain it;
- anything else about the user or their setup: real name, other email addresses, location, host
  name, distribution, kernel, hardware, display names, network addresses, installed
  software, their apps, files or favorites.

**Allowed** (the user's decisions):
- that it's a Plasma 6 environment, on Wayland, with multiple monitors;
- that a Plasma 5 virtual machine is used for comparison;
- Plasma, Qt and KDE Frameworks version numbers;
- the public git identity (name and email) and the UTC offset in commit dates.

If something isn't clearly on the allowed list, ask the user. If they allow it for good, add it
here.

When something is found:
- Findings are masked. When you tell the user about one, give the commit and the kind of
  information, and don't copy the value into any file, commit or release note.
- A false positive (such as a login name that is also an ordinary word in a translation) can be
  passed with `--accept ID`, but only after the user approves that finding.
- For a real leak in unpushed commits, a new commit that removes it isn't enough, because the
  history keeps it. Rewriting the commits needs the user's OK. Make a backup branch first and
  don't push it.
- If the commit is already on origin, tell the user right away. A leaked key must be revoked,
  whatever happens to the history.
- Never write a personal value into the script or this skill, not even to block it.

## 3. Prepare locally

```bash
.claude/scripts/oz-release.py prepare 1.02 --summary "Short description" \
    --trailer "Co-Authored-By: ..."
```
Use the attribution line you'd put on any commit. The summary becomes the tag message and the
title of the notes, so it's public too.

It scans again, then bumps the version in temporary worktrees and tests both branches there: smoke,
and the Leave button with logout confirmation on and off. The six runs go in parallel and take
about 15 seconds, in invisible sessions, so nothing opens on the user's screen. If a test fails, nothing has changed.
If all pass, it fast-forwards the branches, tags, builds and checks both packages, and drafts the
notes. Nothing is pushed.

If the release changes something those tests don't cover, test that too (`widget-testing` skill).

## 4. Write the release notes

Finish every TODO in `RELEASE-NOTES-vX.YY.md`; `push` refuses while any remain. Follow the previous
version's notes for style:
- Write for users: what they'd have noticed, not how the code changed. Read the commit bodies
  instead of guessing from the subjects.
- Leave out commits users can't notice (tests, docs, tooling).
- Point out behaviour that could surprise someone, such as shutting down without asking.
- Say what was really tested, and copy the known issues that still apply.
- The personal information rules above apply here too. `push` scans the notes.

## 5. Push

```bash
.claude/scripts/oz-release.py push 1.02
```
It rechecks the packages and checksums, repeats the scan with the tags and notes included, then
pushes the three branches and both tags together, without forcing. A user who asked for a release
has asked for this push. If they only asked to prepare one, stop before it.

Never move a tag that has been pushed. If something is wrong after the push, tell the user and
suggest a new version.

## 6. Hand over

The user publishes the release on GitHub. Give them the link and the three file paths that `push`
prints. After they publish:
```bash
.claude/scripts/oz-release.py verify 1.02
```
It compares the attached files and the checksums in the description with the local ones. (The
v1.00 description went out with checksums from an earlier build.)

Offer to install the enhanced build (`oz-install.sh` on `enhancements`); don't do it unasked.
