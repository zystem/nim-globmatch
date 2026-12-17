# Package
version       = "0.1.0"
author        = "Andrii Zahriadskyi"
description   = "Glob pattern matcher in plain Nim: **, {a,b}, classes, UTF-8, linear time, no C library."
license       = "MIT"
srcDir        = "src"
installFiles  = @["LICENSE"]

# Dependencies
requires "nim >= 1.6.0"

# Tasks
task test, "Run the tests; the result is build/junit-test_globmatch.xml":
  mkDir "build"
  exec "nim c -r --nimcache:build/nimcache/test --path:src --out:build/test_globmatch tests/test_globmatch.nim"

task example, "Build and run the example":
  mkDir "build"
  exec "nim c -r --nimcache:build/nimcache/example --path:src --out:build/basic examples/basic.nim"
