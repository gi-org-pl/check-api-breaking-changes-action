# check-api-breaking-changes-action

A GitHub Action that compares two OpenAPI documents with [oasdiff](https://github.com/oasdiff/oasdiff) and fails on a breaking change, unless the pull request title marks one with `!`, as in `feat!: Drop the v1 endpoints`. Every change of the API goes to the job summary, and every breaking change to an annotation.

## Requirements

- A Linux runner (x64 or ARM64) or a macOS runner, with `bash`, `curl`, `jq` and `tar`. GitHub-hosted runners have them.
- Both documents in JSON, as files in the workspace or URLs. A document that the job builds, such as the one of the pull request, has to be saved to a file by an earlier step.

## Usage

```yaml
- name: Check the API for breaking changes
  uses: gi-org-pl/check-api-breaking-changes-action@<commit SHA> # v1.0.0
  with:
    base: https://api.example.com/api-json
    revision: output/api-json.json
```

## Inputs

| Input | Description | Required | Default |
|---|---|---|---|
| `base` | OpenAPI document to compare with, such as the one production serves: a JSON file in the workspace or a URL | Yes | |
| `revision` | OpenAPI document of the change: a JSON file in the workspace or a URL | Yes | |
| `title` | Pull request title. A `!` before the colon lets breaking changes pass | No | the title of the pull request |
| `severity-levels` | oasdiff file in the workspace that changes the severity of some changes | No | the defaults of oasdiff |

## Example workflow

```yaml
name: integrate

on:
  pull_request:

jobs:
  api:
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    permissions:
      contents: read
    steps:
      - name: Checkout repository
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - name: Run Docker environment
        run: docker compose up -d --build --wait
      - name: Save the OpenAPI document of the pull request
        run: mkdir -p output && curl -fsS http://localhost:3000/api-json -o output/api-json.json
      - name: Check the API for breaking changes
        uses: gi-org-pl/check-api-breaking-changes-action@<commit SHA> # v1.0.0
        with:
          base: https://api.example.com/api-json
          revision: output/api-json.json
          severity-levels: .github/api-severity-levels.txt
```

## How it works

- It downloads oasdiff for the runner and checks the archive against the SHA-256 pinned in `check-api-breaking-changes.sh`.
- It removes the `__Host-` and `__Secure-` prefixes from cookie names in both documents. Browsers accept them only over HTTPS, so an app started in CI documents the same cookie without them.
- `oasdiff changelog` writes every change to the job summary, and `oasdiff breaking --fail-on ERR` turns each breaking change into an annotation. `allOf` is flattened, and `$ref`s to other files or URLs are refused.
- A title with `!` keeps the annotations, but the step passes.

`oasdiff checks` lists every change oasdiff knows with its severity. A `severity-levels` file changes some of them, one per line. For example, an API that rejects unknown fields breaks its clients when it removes a request field, which oasdiff counts only as a warning:

```text
request-property-removed err
```

## Updating

Dependabot does not see oasdiff. A new version is a change to `OASDIFF_VERSION` and the three checksums at the top of `check-api-breaking-changes.sh`, taken from `checksums.txt` of the release.

Every merge to `main` that changes the action releases the next version, picked by the title of the pull request. Run the `release` workflow by hand to release without a pull request.

## License

MIT
