(string) @string

(pair
  key: (_) @string.special.key)

(number) @number

[
  (null)
  (true)
  (false)
] @constant.builtin

; The grammar ends `\u00e9` after its `u`, so that kind stays one color with the string.
((escape_sequence) @escape
  (#match? @escape "^\\\\[^u]"))

(comment) @comment
