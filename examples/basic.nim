import globmatch

echo globMatch("src/**/*.nim", "src/a/b/main.nim")        # true
echo globMatch("src/**/*.nim", "src/main.nim")            # true: ** may be empty
echo globMatch("*.{nim,nims}", "config.nims")             # true
echo globMatch("*", "a/b")                                # false: * stops at /
echo globMatch("*", ".env")                               # false: a leading dot
echo globMatch("*", ".env", {goMatchDot})                 # true

# Compile once, match many times.
let g = compileGlob("**/*.{c,h}")
for f in ["a.c", "include/a.h", "a.o"]:
  echo f, " ", g.match(f)
