@moduledoc """
bajon (バージョン) — versions as values: text read into a version by its scheme, two versions ordered, a version bumped by one part, and a version written back as canonical text.

A version is `{major:, minor:, patch:, pre:, build:}`: three counts, the
pre-release identifiers (a list, empty for a release) and the build
metadata (text, or nil). The scheme is a parameter, so a second scheme is
one more row of SCHEMES, never a second word. Semver follows SemVer 2.0.0:
a leading `v` is a tag's spelling and reads the same, build metadata never
orders (§10), and a pre-release orders below its release (§11).

    render(bump(parse("v1.4.2", :semver), :minor)) #=> "1.5.0"
"""

use("junjo", %i[compare_lists compare_values])
use("moji", %i[after_first before_first char_index drop_chars])
use("retsu", %i[concat_lists first last size zip])

@doc """
SCHEMES: The version schemes bajon reads.

    SCHEMES #=> [:semver]
"""
SCHEMES = [:semver]

@doc """
PARTS: The parts a version can be bumped by, largest first.

    PARTS[0] #=> :major
"""
PARTS = %i[major minor patch pre]

@doc """
IDENT_CHARS: The characters of a pre-release identifier, in the order they sort.

    size(split(IDENT_CHARS, "")) #=> 63
"""
IDENT_CHARS = "-0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

@doc """
schemes: the version schemes `parse` reads.

    schemes #=> [:semver]
"""
def schemes()
  SCHEMES
end

@doc """
numeric?: whether an identifier is a number as semver writes one: digits only, and no leading zero unless it is 0.

    numeric?("10") #=> true
    numeric?("01") #=> false
    numeric?("rc1") #=> false
"""
def numeric?(s)
  s != "" and
    every?((ch) -> char_index("0123456789", ch) >= 0, split(s, "")) and
    (s == "0" or not starts_with?(s, "0"))
end

@doc """
identifier?: whether a pre-release identifier is well formed: one or more of `[0-9A-Za-z-]`, and a numeric one carries no leading zero.

    identifier?("rc") #=> true
    identifier?("") #=> false
    identifier?("007") #=> false
"""
def identifier?(s)
  s != "" and
    every?((ch) -> char_index(IDENT_CHARS, ch) >= 0, split(s, "")) and
    (
      numeric?(s) or
      not every?((ch) -> char_index("0123456789", ch) >= 0, split(s, ""))
    )
end

@doc """
cut: A text split at the first separator; nil after it when the text holds none.

    cut("1.2+b", "+") #=> ["1.2", "b"]
    cut("1.2", "+") #=> ["1.2", nil]
"""
def cut(t, sep)
  if char_index(t, sep) >= 0
    [before_first(t, sep), after_first(t, sep)]
  else
    [t, nil]
  end
end

@doc """
parse: text read as a version of `scheme`, or nil when it is not one. A scheme bajon does not read raises `:unknown_scheme`.

    parse("1.2.3-rc.1+b5", :semver) #=> {major: 1, minor: 2, patch: 3, pre: ["rc", "1"], build: "b5"}
    parse("v0.10.0", :semver)[:minor] #=> 10
    parse("1.2", :semver) #=> nil
    parse("latest", :semver) #=> nil
"""
def parse(text, scheme)
  if not member?(scheme, SCHEMES)
    raise(
      :unknown_scheme,
      "bajon reads #{join(map(to_s, SCHEMES), ", ")}, not #{scheme}"
    )
  end
  t = to_s(text or "")
  bare = if starts_with?(t, "v")
    drop_chars(t, 1)
  else
    t
  end
  plus = cut(bare, "+")
  dash = cut(plus[0], "-")
  core = split(dash[0], ".")
  pre = if dash[1].nil?
    []
  else
    split(dash[1], ".")
  end
  build_ok = plus[1].nil? or every?(identifier_char_run?, split(plus[1], "."))
  if size(core) == 3 and
      every?(numeric?, core) and
      every?(identifier?, pre) and
      build_ok
    {
      major: to_int(core[0]),
      minor: to_int(core[1]),
      patch: to_int(core[2]),
      pre:,
      build: plus[1]
    }
  end
end

@doc """
identifier_char_run?: Whether a text is one or more identifier characters and nothing else.

    identifier_char_run?("rc-1") #=> true
    identifier_char_run?("rc.1") #=> false
"""
def identifier_char_run?(s)
  s != "" and every?((ch) -> char_index(IDENT_CHARS, ch) >= 0, split(s, ""))
end

@doc """
ident_key: An identifier as its characters' sort positions.

    ident_key("-0") #=> [0, 1]
"""
def ident_key(s)
  map((ch) -> char_index(IDENT_CHARS, ch), split(s, ""))
end

@doc """
compare_ident: Two pre-release identifiers in semver order: numbers by value, and a number below a word.

    compare_ident("2", "10") #=> -1
    compare_ident("2", "rc") #=> -1
"""
def compare_ident(x, y)
  if numeric?(x) and numeric?(y)
    compare_values(to_int(x), to_int(y))
  elsif numeric?(x)
    -1
  elsif numeric?(y)
    1
  else
    compare_lists(ident_key(x), ident_key(y))
  end
end

@doc """
compare_pre: Two pre-release lists in semver order; of two that agree, the shorter is the lower.

    compare_pre(["rc"], %w[rc 1]) #=> -1
"""
def compare_pre(xs, ys)
  if xs == [] and ys == []
    0
  elsif xs == []
    -1
  elsif ys == []
    1
  else
    c = compare_ident(first(xs), first(ys))
    if c == 0
      compare_pre(drop(1, xs), drop(1, ys))
    else
      c
    end
  end
end

@doc """
compare: -1, 0 or 1 as version `a` orders below, level with or above `b`. A pre-release orders below its release; build metadata never orders.

    compare(parse("1.10.0", :semver), parse("1.9.9", :semver)) #=> 1
    compare(parse("1.0.0-rc.1", :semver), parse("1.0.0", :semver)) #=> -1
    compare(parse("1.0.0+a", :semver), parse("1.0.0+b", :semver)) #=> 0
"""
def compare(a, b)
  core = compare_lists(
    [a[:major], a[:minor], a[:patch]],
    [b[:major], b[:minor], b[:patch]]
  )
  if core != 0
    core
  elsif a[:pre] == [] and b[:pre] == []
    0
  elsif a[:pre] == []
    1
  elsif b[:pre] == []
    -1
  else
    compare_pre(a[:pre], b[:pre])
  end
end

@doc """
next_pre: The next pre-release: its last number counted up, or a first one added.

    next_pre(["rc", "1"]) #=> ["rc", "2"]
    next_pre(["rc"]) #=> ["rc", "0"]
"""
def next_pre(pre)
  if pre == []
    ["0"]
  elsif numeric?(last(pre))
    concat_lists(drop_last(pre), [to_s(to_int(last(pre)) + 1)])
  else
    concat_lists(pre, ["0"])
  end
end

@doc """
drop_last: A list without its last element.

    drop_last([1, 2, 3]) #=> [1, 2]
"""
def drop_last(xs)
  take(size(xs) - 1, xs)
end

@doc """
bump: the next version by one part: `:major`, `:minor`, `:patch` or `:pre`. The build metadata drops. A pre-release's `:patch` is its own release; `:pre` counts the last numeric identifier up, or starts one. Another part raises `:unknown_part`.

    render(bump(parse("1.4.2", :semver), :major)) #=> "2.0.0"
    render(bump(parse("1.4.2", :semver), :patch)) #=> "1.4.3"
    render(bump(parse("1.4.3-rc.1", :semver), :patch)) #=> "1.4.3"
    render(bump(parse("1.4.3-rc.1", :semver), :pre)) #=> "1.4.3-rc.2"
    render(bump(parse("1.4.2", :semver), :pre)) #=> "1.4.3-0"
"""
def bump(version, part)
  v = version
  if part == :major
    {major: v[:major] + 1, minor: 0, patch: 0, pre: [], build: nil}
  elsif part == :minor
    {major: v[:major], minor: v[:minor] + 1, patch: 0, pre: [], build: nil}
  elsif part == :patch
    if v[:pre] == []
      {
        major: v[:major],
        minor: v[:minor],
        patch: v[:patch] + 1,
        pre: [],
        build: nil
      }
    else
      {
        major: v[:major],
        minor: v[:minor],
        patch: v[:patch],
        pre: [],
        build: nil
      }
    end
  elsif part == :pre
    if v[:pre] == []
      {
        major: v[:major],
        minor: v[:minor],
        patch: v[:patch] + 1,
        pre: ["0"],
        build: nil
      }
    else
      {
        major: v[:major],
        minor: v[:minor],
        patch: v[:patch],
        pre: next_pre(v[:pre]),
        build: nil
      }
    end
  else
    raise(
      :unknown_part,
      "bajon bumps #{join(map(to_s, PARTS), ", ")}, not #{part}"
    )
  end
end

@doc """
render: a version as its canonical text, with no `v`: a tag is `"v" + render(version)`.

    render({major: 1, minor: 2, patch: 3, pre: ["rc", "1"], build: "b5"}) #=> "1.2.3-rc.1+b5"
    render(parse("v2.0.0", :semver)) #=> "2.0.0"
"""
def render(version)
  core = "#{version[:major]}.#{version[:minor]}.#{version[:patch]}"
  pre = if version[:pre] == []
    ""
  else
    "-#{join(version[:pre], ".")}"
  end
  build = if version[:build].nil?
    ""
  else
    "+#{version[:build]}"
  end
  "#{core}#{pre}#{build}"
end

@doc """
raised: the kind f raises, nil when it raises nothing. blue loads this package in a frame that reaches no host, so it cannot take tesuto's raises?, whose package does.

    raised(() -> 1) #=> nil
"""
def raised(f)
  f()
  nil
rescue e
  e.kind
end

test "semver precedence follows SemVer 2.0.0 §11's own example chain"
  chain = %w[
    1.0.0-alpha
    1.0.0-alpha.1
    1.0.0-alpha.beta
    1.0.0-beta
    1.0.0-beta.2
    1.0.0-beta.11
    1.0.0-rc.1
    1.0.0
  ]
  vs = map((t) -> parse(t, :semver), chain)
  pairs = zip(drop_last(vs), drop(1, vs))
  assert every?((p) -> compare(p[0], p[1]) == -1, pairs)
  assert every?((p) -> compare(p[1], p[0]) == 1, pairs)
  assert every?((v) -> compare(v, v) == 0, vs)
end

test "core numbers order as numbers, not as text"
  assert compare(parse("0.10.0", :semver), parse("0.9.1", :semver)) == 1
  assert compare(parse("2.0.0", :semver), parse("1.99.99", :semver)) == 1
  assert compare(parse("1.2.3", :semver), parse("1.2.4", :semver)) == -1
end

test "malformed text is no version, and an unknown scheme or part is refused"
  bad = %w[
    1.2
    1.2.3.4
    01.2.3
    1.02.3
    1.2.3-
    1.2.3-01
    1.2.3-a..b
    1.2.3+
    a.b.c
    latest
  ]
  assert every?((t) -> parse(t, :semver).nil?, bad)
  assert parse(nil, :semver).nil?
  assert parse("1.2.3-0", :semver)[:pre] == ["0"]
  assert raised(() -> parse("2026.12.21", :calver)) == :unknown_scheme
  assert raised(() -> bump(parse("1.0.0", :semver), :epoch)) == :unknown_part
end

test "bump and render round-trip each part"
  v = parse("v1.4.2+sha.abc", :semver)
  assert render(v) == "1.4.2+sha.abc"
  assert render(bump(v, :major)) == "2.0.0"
  assert render(bump(v, :minor)) == "1.5.0"
  assert render(bump(v, :patch)) == "1.4.3"
  assert render(bump(parse("1.4.3-beta", :semver), :pre)) == "1.4.3-beta.0"
  assert render(bump(parse("1.4.3-rc.9", :semver), :pre)) == "1.4.3-rc.10"
  assert compare(bump(v, :patch), v) == 1
  assert compare(bump(v, :pre), v) == 1
end

test "a text splits at its first separator only, and an identifier is letters, digits and hyphens"
  assert cut("a+b+c", "+") == %w[a b+c]
  assert map(identifier_char_run?, ["x-1", "", "a b", "é"]) ==
    [true, false, false, false]
end

test "semver's own order: numbers by value, numbers below words, a longer list above its prefix"
  assert compare_ident("9", "11") == -1
  assert compare_ident("alpha", "9") == 1
  assert compare_ident("alpha", "beta") == -1
  assert ident_key("Az") == [11, 62]
  assert compare_pre(["alpha"], %w[alpha 1]) == -1
  assert compare_pre(%w[alpha beta], %w[alpha 1]) == 1
  assert compare_pre([], []) == 0
end

test "the next pre-release counts its last number up, or starts one"
  assert next_pre([]) == ["0"]
  assert next_pre(%w[rc 9]) == %w[rc 10]
  assert next_pre(["beta"]) == %w[beta 0]
  assert drop_last(["a"]) == []
  assert [SCHEMES, PARTS] == [schemes, %i[major minor patch pre]]
end
