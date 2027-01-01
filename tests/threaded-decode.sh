#!/bin/sh
# Usage: sh tests/threaded-decode.sh /path/to/brotli
set -eu
br=$(realpath "$1")
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cd "$dir"

# Exercise several buffer swaps and a partial final buffer.
dd if=/dev/zero of=source bs=65536 count=37 2>/dev/null
printf 'tail\n' >> source
"$br" -1 -o a.br source
"$br" -d -T 2 < a.br > stream
cmp source stream
"$br" -d -T 1 -o serial a.br
cmp source serial

# Keep the compressed input large enough to exercise asynchronous reads.
dd if=/dev/urandom of=random bs=65536 count=19 2>/dev/null
"$br" -1 random
"$br" -d -T 3 random.br -o result
cmp random result
"$br" -t -T 2 random.br
cat random.br a.br > joined.br
"$br" -dK -T 4 joined.br
cat random source > joined.expected
cmp joined.expected joined
if "$br" -d -T 3 joined.br -o trailing 2>error; then exit 1; fi
test ! -e trailing
dd if=random.br of=short.br bs=262144 count=3 2>/dev/null
if "$br" -d -T 3 short.br 2>error; then exit 1; fi
test ! -e short

printf 'second\n' > second
"$br" -1 -o b.br second
cp a.br c.br
"$br" -t -T 0 a.br b.br c.br
"$br" -d --threads=2 a.br b.br c.br
cmp source a
cmp second b
cmp source c
cat a.br b.br > both.br
"$br" -dK -T 2 both.br
cat source second > expected
cmp expected both

# Failed jobs must keep the input and discard incomplete output.
dd if=a.br of=bad.br bs=1 count=2 2>/dev/null
cp b.br good.br
if "$br" -d -T 2 good.br bad.br 2>error; then exit 1; fi
cmp second good
test ! -e bad
if "$br" -dj -T 2 bad.br 2>error; then exit 1; fi
test -f bad.br
test ! -e bad
if test -c /dev/full; then
  ln -s /dev/full full
  if "$br" -dfj -T 2 -o full a.br 2>error; then exit 1; fi
  test -f a.br
fi
