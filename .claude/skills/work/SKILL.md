---
name: work
description: Run the full work pipeline for a Jira ticket in project SCRUM — plan, implement on a branch, review with the code-reviewer agent, build, open a GitHub PR, post the review verdict as a required status check, and update Jira. Use when the user types /work SCRUM-<n> or asks to "work on" / "pick up" a SCRUM ticket.
argument-hint: SCRUM-<number>
---

# /work — ticket to pull request

Input: a Jira key such as `SCRUM-12` (in `$ARGUMENTS`). If none is given, list the To Do issues in SCRUM (`searchJiraIssuesUsingJql`, `project = SCRUM AND status = "To Do" ORDER BY priority DESC, created ASC`) and ask which one to take.

## Fixed facts

- Jira site `kamenevmex.atlassian.net`, cloudId `fcea9f00-0e3a-4488-85c6-a9b914dd845e`, project `SCRUM`.
- Statuses: `To Do` → `In Progress` → `In Review` → `Done`. Move an issue with `listJiraIssueTransitions` (via `discover` / `executeRead`) to find the transition id, then `transitionJiraIssue`.
- GitHub repo `Meximus/TestProjectAI`, default branch `main`. PRs are opened with `gh`.
- Status check context: **`claude-review`**. Branch protection on `main` requires it, so a PR cannot merge until it is `success` on the PR's head commit.
- Build command (Xcode must be used explicitly; the active developer dir is Command Line Tools):
  ```
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
    -project TestProjectAI.xcodeproj -scheme TestProjectAI \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "${TMPDIR:-/tmp}/work-dd" build 2>&1 | grep -E "error:|BUILD"
  ```
  Also build `-destination 'platform=macOS'` when shared or macOS code changed.

## Hard rules

- **Never merge a PR**, never approve it, never push to `main`, never force-push. The user reviews and merges every PR themselves.
- Stop and wait for the user at the plan (step 2). Everything else runs through unless something fails.
- Never set `claude-review` to `success` while the reviewer still reports a **Bug**.

## Steps

### 0. Preflight
- `gh auth status` works, `git status` is clean on `main` and `main` is up to date with `origin/main` (`git fetch && git status -sb`). If the tree is dirty, stop and ask what to do with the changes — never stash or discard them silently.

### 1. Pick up the ticket
- `getJiraIssue` for the key: summary, description, acceptance criteria, comments.
- Transition it to **In Progress**.

### 2. Plan (wait for approval)
- Read the relevant code. Write a short plan: what changes, which files, how it will be verified, open questions.
- Ask the user to approve or adjust it. Do not write code until they approve.

### 3. Implement
- `git switch -c SCRUM-<n>-<short-kebab-summary>` from up-to-date `main`.
- Make the change. Keep it scoped to the ticket.

### 4. Local review loop
- Run the **code-reviewer** agent on the branch: tell it to review `git diff main...HEAD` plus uncommitted changes, and to build.
- Fix every **Bug** and every **Risk** you agree with; re-run the reviewer. At most 3 rounds — if Bugs remain after that, stop and report to the user.
- Run the build command yourself; it must say `BUILD SUCCEEDED`.

### 5. Commit, push, open the PR
- Commit with a message starting `SCRUM-<n>: ` and ending with the attribution trailer from the system reminder.
- `git push -u origin HEAD`.
- `gh pr create --base main --title "SCRUM-<n>: <summary>" --body-file <file>`; the body has: link to `https://kamenevmex.atlassian.net/browse/SCRUM-<n>`, what changed, how it was tested, and the attribution line from the system reminder.

### 6. Post the review to GitHub
- Run the code-reviewer agent once more on the final PR diff (`git diff main...HEAD`), so the posted review matches exactly what is pushed.
- Post its report as a PR comment, headed `## Claude review` and the verdict: `gh pr comment <n> --body-file <file>`.
  (A review from the author's account can't approve or request changes on its own PR, so it's a comment.)
- Set the status on the head commit:
  ```
  SHA=$(git rev-parse HEAD)
  gh api repos/Meximus/TestProjectAI/statuses/$SHA \
    -f state=<success|failure> -f context=claude-review \
    -f description="<Looks good | Minor issues | Needs changes — short reason>"
  ```
  `success` when the verdict is **Looks good** or **Minor issues** with no Bugs; otherwise `failure`, then go back to step 4, push the fix, and repeat step 6 (a new push means a new SHA, which needs its own status).

### 7. Hand over
- Transition the ticket to **In Review** and add a Jira comment (`addOrEditJiraIssueComment`) with the PR link, a summary of the change and the review verdict.
- Tell the user the PR link and that it's waiting for their review and merge.

### 8. After the user merges (when they say so, or on a later /work run that finds the PR merged)
- `gh pr view <n> --json state` shows `MERGED` → transition the ticket to **Done**, `git switch main && git pull`, delete the local branch.
