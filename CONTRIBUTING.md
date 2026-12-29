# Contributing to Terminal4D

Found a security problem? Do not open an issue; follow [SECURITY.md](SECURITY.md).

## Layout

`src` holds the library units and nothing else, so a search path on `src` never picks up test code. The
`Terminal4D.Core.*` units use only the RTL; `Terminal4D.ConPty` adds the Windows API, and the
`Terminal4D.Vcl.*` units add the VCL. Keep it that way: a parser change must not need the VCL.

## Building and running the tests

You need Delphi 13 with DUnitX, which ships with RAD Studio. From a RAD Studio command prompt in the
repository root:

```bat
msbuild tests\Terminal4D.Tests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
tests\Win32\Debug\Terminal4D.Tests.exe --exitbehavior:Continue
msbuild packages\Terminal4D.dproj /t:Build /p:Config=Release /p:Platform=Win64
msbuild demo\Terminal4DDemo.dproj /t:Build /p:Config=Debug /p:Platform=Win32
```

The Debug configuration of the tests has range and overflow checking switched on. The tests also build and
run for Win64 (`tests\Win64\Debug`), and the package also builds for Win32.

A build must finish with zero hints and zero warnings, W1071 and W1072 included (the package enables
both). Fix those by giving the target the wider type; a cast is fine only where the value is guaranteed to
fit, by a check right before the cast or by construction.

The tests in the category `Integration` start real processes through ConPTY. Skip them while you work
with `--exclude:Integration`.

## Tests

Every change needs tests, named `Subject_Scenario_Expectation`. A bug fix starts with a test that fails
before the fix. Parser and screen buffer tests feed text to `TTermParser.Process` and check the cells; they
need no process and no window.

Output from the child process is untrusted. A change to the parser or the screen buffer that reads a
length, a count or an index from that output must bound it, and needs a test with an oversized value.

## Pull requests

One subject per pull request. Follow the style of the code around your change, and update the README when
you change public behaviour or the list of supported sequences. Do not copy code from GPL-licensed
terminal emulators. By contributing, you agree that your contribution is released under the
[MIT License](LICENSE).
