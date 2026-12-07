#!/bin/bash
# Reads xcodebuild output on stdin and prints only what matters: each compiler
# error and warning once, linker errors, the list of failed commands and the
# final BUILD line. Errors are also emitted as GitHub annotations, so they show
# on the run page and against the file and line in a pull request.
# Usage: xcodebuild ... | tee build.log | scripts/ci-build-filter.sh
exec awk -v root="$PWD/" '
  function annotate(file, line, col, msg) {
    gsub(/%/, "%25", msg); gsub(/\r/, "", msg)
    if (file == "") { print "::error::" msg; return }
    if (index(file, root) == 1) file = substr(file, length(root) + 1)
    print "::error file=" file ",line=" line ",col=" col "::" msg
  }
  failed { print; next }
  /^\/.*: (error|warning): / {
    if (seen[$0]++) next
    print
    if ($0 ~ /: error: /) {
      loc = $0; sub(/: error: .*/, "", loc)
      msg = $0; sub(/^.*: error: /, "", msg)
      n = split(loc, p, ":")
      if (n >= 3) annotate(p[1], p[2], p[3], msg)
      else if (n == 2) annotate(p[1], p[2], 1, msg)
      else annotate(p[1], 1, 1, msg)
    }
    next
  }
  /^(error:|ld:|clang: error:|Undefined symbols)/ {
    if (seen[$0]++) next
    print; annotate("", 0, 0, $0); next
  }
  /^(The following build commands failed|Testing failed)/ { failed = 1; print; next }
  /^\*\* / { print }
'
