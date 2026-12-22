# Agent Tutor versioning

The application version comes from [pubspec.yaml](pubspec.yaml). Each public snapshot has its own Git history on GitHub. Its commit ID differs from the source revision used to build the live app.

## Current snapshot

- Git tag: `v2.0.8`
- App version: `2.0.8`
- Corresponding web build: `v2.0.8-eb3061b45d66`

The [app launcher](https://www.tutor1on1.org/agent/) loads versioned files from `/agent/releases/<release-id>/`. The API uses protocol 3 and has a separate version. The server source and deployment tools stay private.

Public snapshots are published separately from production deployments. A snapshot describes a specific build and can fall behind the live service.
