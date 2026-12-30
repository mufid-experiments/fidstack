---
forms: byte for byte, byte by byte
---

# `in verbatim` instead of `byte for byte`

Use `in verbatim` where the phrase means "exactly the same as the original", such as in `sends the payload in verbatim`. Use plain `verbatim` only where `in` can't stand, such as in `a verbatim copy`.

`byte by byte` is fine when it really means one byte at a time, such as a loop that reads a file byte by byte.
