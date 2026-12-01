# bidama-touroku

touroku (登録): registry — a project published to and resolved from registry backends (sui first, FlakeHub second), each a rendering of the Bluefile and never its truth: `registry` entries judged alone, their publish workflows rendered, a FlakeHub range judged to one exact version for `blue lock`

touroku (登録): a blue bidama: registry — a project published to and resolved from registry backends (sui first, FlakeHub second), each a rendering of the Bluefile and never its truth

## Use

In a project's Bluefile:

```
source("bidama-touroku", "github:pleme-io/bidama-touroku", "bidamas")
```

Then run `blue lock .` and load it from a `.b` file:

```
use("touroku", ...)
```

## Develop

```
nix flake check
BLUE_PATH=bidamas blue test bidamas/touroku/touroku.b
```

`nix flake update blue` takes a new blue.

## History

Split from pleme-io/blue's `bidamas/touroku` with its history.
