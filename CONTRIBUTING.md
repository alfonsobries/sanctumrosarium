# Contributing

Thanks for helping. Bug reports, text corrections, translations and code are all welcome.

## Reporting

- **A mistake in a prayer, mystery or passage:** open an issue with the text as it
  appears and the source it should match. Every text in `content/` comes from a published
  source; a correction needs one too.
- **A bug:** open an issue with the device, OS version, app version and steps to
  reproduce.
- **An idea:** open an issue describing the problem it solves before writing code.

## Development

See [Development](README.md#development) for setup and commands. Before opening a pull
request:

```sh
pnpm format
pnpm typecheck
pnpm test
pnpm native:check
pnpm ios:test       # if you touched iOS
pnpm android:test   # if you touched Android
```

The apps read generated files. After changing `content/`, `packages/`, `shared/copy/` or
`shared/design/`, run `pnpm native:generate` and `pnpm watch:content`, and commit the
result.

## Pull requests

- One change per pull request, with a title in the
  [Conventional Commits](https://www.conventionalcommits.org) format (`feat:`, `fix:`,
  `docs:`...).
- Code, comments and commits in English. User-facing copy lives in `shared/copy/`, in
  Spanish and English.
- Prayer texts are never written from memory: add or change them in `content/` with their
  source.
- What one app does, the other does too, each in its platform's way. If a change covers only
  one, say so in the pull request.

By contributing you agree that your contributions are licensed under the
[MIT License](LICENSE) and that you follow the [Code of Conduct](CODE_OF_CONDUCT.md).
