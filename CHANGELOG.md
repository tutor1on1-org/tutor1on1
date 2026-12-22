# Changelog

## v2.0.8

- Reopen collapsed course roots, including after a reload or a return to the course.
- Restore weighted progress, completion feedback, and configurable send shortcuts. Preserve Chinese input composition while typing.
- Remember course tree preferences and resume previous conversations when a student reopens a topic.

## v2.0.0 — Agent Tutor only

- Move conversations, actions, grading, progress, mistakes, settings and drafts to the server. Import existing archives without regrading.
- Replace browser learning persistence and synchronization with authenticated reads and durable, idempotent commands.
- Preserve accepted work across disconnects, cancellations and process restarts; uncertain executions require explicit continuation.
- Remove the standard tutor, browser providers/OAuth, audio execution and native targets. `/agent/` is the sole app; retire `/app/`.
- Preserve teacher authoring, enrollment, moderation and account controls. Review AI proposals and ZIP changes before publication.
- Update all eight website locales, privacy text and the single release/public-source pipeline.

The entries below are historical and do not describe the v2 architecture.

## 2026-09-09 Browser Cache Recovery

- Propagate browser lock failures to the waiting caller after releasing the
  lock, so missing cached course files can recover without an unhandled error.
- Include the existing browser storage and authentication tests in release
  validation.

## Unreleased - 2026-09-09

- Display a shared Loading... indicator before Flutter starts and remove legacy cache cleanup from the startup wait.
- Publish both web clients through the same validated, compressed, immutable asset pipeline.
- Resume Agent Tutor with the student's input and selected action, without repeating the session instructions or conversation history.
- Queue durable KP artifact refreshes after saving tutor progress, rebuild changed KPs, and remove the unused session upload cache.
- Remove obsolete cache and native recording tests; update browser fixtures and release validation for the current web applications.

## v1.0.65

- Replaced the unusable browser localhost OAuth callback and manual final callback URL/authorization-code handoff with OpenAI's device-code login, an explicit Open ChatGPT action, and automatic completion detection.
- Restored OpenAI Codex (ChatGPT OAuth) to the Chrome client and routed Codex model/tutor traffic through a fixed authenticated API relay that does not persist or log OAuth credentials or prompt/response content.
- Raised the bounded course-bundle entry limit from 10,000 to 100,000 on both client and server so valid production courses remain compatible while ZIP resource limits stay enforced.
- Migrated the public client to Chrome/WebGUI only and removed the Windows and Android source, dependencies, and release targets.
- Added durable browser database/file/audio persistence, continuous cross-tab-safe sync, account-bound auth guards, and bounded ZIP handling.
- Replaced native artifact publishing with an atomic Flutter Web `/app/` release pipeline with preflight validation, full-tree checksums, rollback, a revalidated launcher, and deterministic gzip-compressed immutable release assets.
- Added fail-closed API CORS and browser security configuration; production server/nginx deployment is required before web promotion, with no database schema migration.

## v1.0.59

- Pass confirmation no longer waits for the streaming connection to close after the API has emitted `response.completed`

## v1.0.1

- Windows ZIP now ships `tutor1on1.exe` instead of `family_teacher.exe`
- Windows release packaging now clears stale `build/windows` output before rebuilding so legacy executables do not leak into published ZIPs
- Public release flow now publishes GitHub Release assets in addition to the server APK/ZIP and website sync
- Validation now fails fast on non-zero analyze/test exits instead of reporting a false green release precheck

## v1.0

- First public client-only open-source snapshot
- Apache-2.0 license
- Local offline admin bootstrap removed from the client
- Public README and snapshot export flow added
- Static website prepared to point at versioned GitHub Release assets
