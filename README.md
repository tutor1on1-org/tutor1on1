# Tutor1on1 · Agent Tutor

This repository contains the Flutter web client and the eight-language website for [Tutor1on1](https://www.tutor1on1.org/). The [live app](https://www.tutor1on1.org/agent/) runs in Chrome. The live revision is recorded in the [deployment manifest](https://www.tutor1on1.org/deployment.json).

Students study courses, ask questions, practise, and review saved mistakes. Teachers manage courses, enrolment, and progress. The server runs the tutor and stores learning records. The client displays server state, keeps sign-in information and view preferences in the browser, and sends commands to the API.

## Contribute

1. Fork this repository and create a branch from `main` in your fork.
2. Make a focused change. Start in [lib/agent](lib/agent) for the app or [website/content.json](website/content.json) for website text.
3. Run the relevant checks below. Include the steps you tested and screenshots for visible changes. Remove personal data from any examples.
4. Open a pull request against [tutor1on1-org/tutor1on1](https://github.com/tutor1on1-org/tutor1on1) on `main`. Describe the problem and the expected behaviour.

## Publish as a collaborator

Collaborators with write access can push directly to `main`. Every push to `main`, including a merged pull request, starts the [Web workflow](https://github.com/tutor1on1-org/tutor1on1/actions/workflows/web.yml). Pull requests run the checks without deploying.

GitHub builds the frontend and website together, runs the tests, and checks Chrome at desktop and phone widths. A passing build of the latest commit publishes automatically. No manual approval or server login is needed. For a rollback, revert the change on `main` and push the revert.

For a version bump, update `pubspec.yaml`, `website/site.js` and [VERSIONING.md](VERSIONING.md) together and regenerate the website. Ordinary fixes can keep the same version. Each deployment has its own commit-based URL.

## Run and check the client

Use Flutter with web support and Chrome. The workflow is tested with Flutter 3.38.7. Run these commands from the repository root.

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

The tests run without a live account. The backend is private. For local development, point the client at a compatible test API you control. Replace the example address with your test endpoint.

```sh
flutter run -d chrome --dart-define=AUTH_BASE_URL=http://localhost:8080
```

Without an override the client uses the live API. Signing in can end another session, and actions can change real learning records. Never commit credentials or include them in issue reports.

To validate the web shell with PowerShell 7 and build the release client, run the following commands.

```sh
pwsh -NoProfile -File scripts/validate_web_shell.ps1
flutter build web --release --base-href /agent/ --pwa-strategy=none --no-web-resources-cdn --no-pub
```

## Edit the website

Edit [website/content.json](website/content.json) or [the renderer](scripts/render_website.py). Use Python 3 to regenerate the pages, check the output, and preview the site at [localhost](http://localhost:8000/).

```sh
python3 scripts/render_website.py
python3 scripts/render_website.py --check
python3 -m http.server 8000 --bind 127.0.0.1 --directory website
```

Include regenerated pages in your pull request.

## Source and licence

See [VERSIONING.md](VERSIONING.md) for release details and [CHANGELOG.md](CHANGELOG.md) for changes. The application code uses the [Apache License 2.0](LICENSE). Teachers retain rights to their course materials.
