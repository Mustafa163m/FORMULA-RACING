# FORMULA-RACING bounded AI agent

This agent is intentionally manual and bounded. It runs only when a maintainer
dispatches the `FORMULA RACING AI Agent` workflow on the
`ai-agent-development` branch.

## Current behavior

1. Reads text source files from a strict project allowlist.
2. Sends one task and bounded source context to the configured Runcrate model.
3. Accepts a strict JSON response containing complete file contents.
4. Rejects paths outside the source allowlist, duplicate paths, oversized files,
   workflow edits, and arbitrary commands.
5. Writes the accepted source files, runs lightweight validation, and commits
   only to `ai-agent-development`.

The model is never allowed to execute shell commands or access repository
secrets. The API key is only passed to the runner process and is never printed.
A failed/quota-blocked provider request applies no changes.

## Required configuration

- GitHub Actions secret: `RUNCRATE_API_KEY`
- A Runcrate model that is actually available to this account.
- GitHub Actions enabled for this repository.

The previously tested Runcrate model returned `402 free_tier_paused`.
Therefore this workflow is a prepared execution path, not proof that model
inference is currently available. Do not enable paid compute or Auto Top-up.

## Run it

On GitHub, open Actions → FORMULA RACING AI Agent → Run workflow.
Select branch `ai-agent-development`, enter one small, testable task, and
choose a model that the provider confirms is available at no charge.

Each run performs exactly one model request and one bounded change set. It does
not run continuously or in the background. Review commits before merging.

## Limits

- This runner does not compile Unreal Engine C++; GitHub-hosted runners do not
  contain the matching Unreal Engine 5.8 installation.
- Static checks are not a substitute for opening the project in Unreal Editor
  and testing on an iPhone.
- The provider adapter currently targets the OpenAI-compatible Runcrate API.

## Dispatch limitation

GitHub only accepts `workflow_dispatch` for a workflow file that exists on the
repository's default branch. This workflow currently exists only on
`ai-agent-development` to keep `main` untouched. To make it appear in the
Actions UI, the repository owner must approve adding a small dispatcher workflow
to `main`; that dispatcher can still check out and write only to
`ai-agent-development`. No such change has been made.

## Explicit inference approval gate

The workflow input `authorize_model_request` defaults to `no`. In that mode,
the runner performs offline checks only and sends no request to Runcrate. Set
it to `yes` only after the exact model's current price and free-tier eligibility
have been verified and you explicitly approve that request. The current default
model previously returned `402 free_tier_paused`; its current availability and
price have not been verified.
