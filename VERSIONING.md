# Agent Tutor versioning

The application version comes from [pubspec.yaml](pubspec.yaml). The Web workflow appends the first 12 characters of the GitHub commit ID to the release tag for each build.

## Application version

- Git tag: `v2.0.8`
- App version: `2.0.8`

The [app launcher](https://www.tutor1on1.org/agent/) loads versioned files from `/agent/releases/<release-id>/`. The API uses protocol 3 and has a separate version. The server source and deployment tools stay private.

A successful build on `main` updates the [website](https://www.tutor1on1.org/deployment.json) and [client](https://www.tutor1on1.org/agent/release.json) together. Both manifests identify the GitHub commit. Git tags are separate milestones.
