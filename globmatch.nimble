# Package
version       = "0.1.0"
author        = "Andrii Zahriadskyi"
description   = "Glob pattern matcher in plain Nim: **, {a,b}, classes, UTF-8, linear time, no C library."
license       = "MIT"
srcDir        = "src"

# Dependencies
requires "nim >= 1.6.0"

# Tasks

# These warnings are errors in the builds of this repository. The compiler has
# no "all warnings are errors" switch (--warningAsError takes one name), so the
# list is explicit; all of the names exist in Nim 1.6 and in Nim 2.
const strictWarnings = " --warningAsError:Deprecated:on" &
  " --warningAsError:UnusedImport:on --warningAsError:ProveInit:on" &
  " --warningAsError:UnsafeDefault:on --warningAsError:UnsafeSetLen:on" &
  " --warningAsError:CaseTransition:on"
task test, "Run the tests; the result is build/junit-test_globmatch.xml":
  mkDir "build"
  exec "nim c -r" & strictWarnings & " --nimcache:build/nimcache/test --path:src --out:build/test_globmatch tests/test_globmatch.nim"

task example, "Build and run the example":
  mkDir "build"
  exec "nim c -r" & strictWarnings & " --nimcache:build/nimcache/example --path:src --out:build/basic examples/basic.nim"
