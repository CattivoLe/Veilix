# Contributing

Bug reports, questions and ideas are welcome in
[Issues](https://github.com/CattivoLe/Veilix/issues). Pull requests aren't
accepted: the code is public so that it can be read and checked, and the
[license](LICENSE) doesn't allow changed copies. If you know how to fix
something, describe it in an issue.

Rules for changes to this repository:

- Run `./gradlew testDebugUnitTest` before merging.
- Keep `core/` free of Android UI code. It's the part that shares the format
  with the iOS app.
- **Format changes need three things together:** an update to
  [docs/FORMAT.md](docs/FORMAT.md), new files in [test-vectors](test-vectors)
  with a row in the table at the end of FORMAT.md, and a version bump that
  keeps old images readable. Images people already made must keep opening.
- No network access, analytics or crash reporting. The app has no `INTERNET`
  permission, and that won't change.
- New UI strings go into `values/strings.xml` and into every translation.
