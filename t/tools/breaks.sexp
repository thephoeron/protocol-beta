;;; The deliberate breaks: (description file old-text new-text test...).
;;; OLD-TEXT has to occur exactly once in src/FILE.lisp.
(("a varint may run past the end of its message" "reader"
  "(when (>= position end)" "(when (>= position (length octets))"
  within-a-message)
 ("a 65th bit is dropped quietly" "reader"
  "(and (= shift 63) (> octet 1))" "(and (= shift 63) (> octet 127))"
  bad-varints)
 ("an 11th octet is read" "reader"
  "(and (= shift 63) (> octet 1))" "(and (= shift 63) (< 1 octet 128))"
  bad-varints)
 ("field number 0 is accepted" "reader"
  "(<= 1 number +max-field-number+)" "(<= 0 number +max-field-number+)"
  bad-tags)
 ("the largest field number is refused" "reader"
  "(<= 1 number +max-field-number+)" "(<= 1 number (ash 1 20))"
  tags)
 ("a bad tag is reported after its octets" "reader"
  "(setf (reader-position reader) start)
      (fail reader 'invalid-tag))
    (values" "(fail reader 'invalid-tag))
    (values"
  bad-tags)
 ("a length isn't checked" "reader"
  "(require-octets reader length)
    length" "length"
  lengths-are-checked-first)
 ("a length one too large passes" "reader"
  "(when (> count (- (reader-end reader) (reader-position reader)))"
  "(when (> count (- (reader-end reader) (reader-position reader) -1))"
  lengths-are-checked-first)
 ("fixed-width integers are read big-endian" "reader"
  "(aref octets (+ position index)) (* 8 index)" "(aref octets (+ position index)) (* 8 (- size index 1))"
  fixed-widths)
 ("the reader stays put after a fixed-width integer" "reader"
  "(incf (reader-position reader) size)" "nil"
  lengths-that-fit)
 ("the reader stays put after octets" "reader"
  "(prog1 (subseq (reader-octets reader) start (+ start length))
      (incf (reader-position reader) length))" "(subseq (reader-octets reader) start (+ start length))"
  lengths-that-fit)
 ("the outer end isn't restored" "reader"
  "(setf (reader-end reader) end)" "end"
  within-a-message)
 ("nesting isn't counted" "reader"
  "(decf (reader-depth-left reader))" "nil"
  depth-limit)
 ("leaving a level counts another" "reader"
  "(incf (reader-depth-left reader))" "nil"
  siblings-share-a-depth)
 ("the size limit is off by one" "reader"
  "(> (- end start) max-size)" "(>= (- end start) max-size)"
  size-limit)
 ("a group ends at any end tag" "reader"
  "((= inner-number number)" "(t"
  skipping)
 ("zigzag forgets the sign" "reader"
  "(- (logand value 1))" "(logand value 1)"
  signed-integers-round-trip zigzag-known-answers)
 ("signed integers stay unsigned" "reader"
  "(if (logbitp 63 value)" "(if (logbitp 62 value)"
  signed-integers-at-the-edges)
 ("varints carry eight bits an octet" "writer"
  "(byte 7 (* 7 index))" "(byte 7 (* 8 index))"
  varint-known-answers varints-round-trip)
 ("growing the buffer loses what was written" "writer"
  "(replace new old :start1 start :start2 (writer-start writer))" "nil"
  writer-grows)
 ("the writer has no size limit" "writer"
  "(> size (writer-max-size writer))" "(> size (* 2 (writer-max-size writer)))"
  writer-limits)
 ("a nested value's length counts what came before" "writer"
  "(- (writer-size writer) before)" "(writer-size writer)"
  measured-writing)
 ("zigzag is off by one for negative integers" "writer"
  "(1- (* -2 value))" "(* -2 value)"
  zigzag-known-answers signed-integers-round-trip)
 ("two octets of UTF-8 get the wrong lead" "writer"
  "(2 (logior #xC0 (ash code -6)))" "(2 (logior #xC0 (ash code -7)))"
  known-text text-round-trips)
 ("half a surrogate pair is written" "writer"
  "(unless code" "(unless (or code (setf code 63 start (1- end)))"
  surrogate-pairs)
 ("overlong forms are read" "text"
  "((< lead #xC2) nil)" "((< lead #xC0) nil)"
  invalid-text)
 ("surrogates are read" "text"
  "(if (= lead #xED) #x9F #xBF)" "#xBF"
  invalid-text)
 ("code points above U+10FFFF are read" "text"
  "(if (= lead #xF4) #x8F #xBF)" "#xBF"
  invalid-text)
 ("a sequence may run past the end" "text"
  "(< index end)" "(< index (length octets))"
  text-inside-a-vector)
 ("surrogate pairs are split a bit off" "text"
  "(ash (- code #x10000) -10)" "(ash code -10)"
  surrogate-pairs)
 ("ties round up" "floats"
  "(digits (round " "(digits (ceiling "
  rounding)
 ("the largest exponent is one too large" "floats"
  "(1- (ash 1 (format-exponent-bits format)))" "(ash 1 (format-exponent-bits format))"
  too-large-for-the-format)
 ("negative zero loses its sign" "floats"
  "(minusp (float-sign value))" "nil"
  special-floats)
 ("fields come in the order they are written" "metaclass"
  "(sort (coerce fields 'simple-vector) #'< :key #'field-number)" "(coerce fields 'simple-vector)"
  slot-options-are-kept)
 ("a class's own field doesn't hide the one it inherits" "metaclass"
  "(not (gethash name layout))" "name"
  unset-fields-read-as-defaults)
 ("setting a member leaves its siblings" "metaclass"
  "(slot-makunbound message (field-name other))" "nil"
  oneof-members-exclude-each-other classes-made-at-run-time)
 ("setting a member clears every other field" "metaclass"
  "(eq (field-oneof other) (field-oneof field))" "t"
  oneof-members-exclude-each-other)
 ("a redefined class keeps its old layout" "metaclass"
  "(setf (cached-layout class) nil)" "nil"
  redefinition)
 ("subclasses of a redefined class keep theirs" "metaclass"
  "(mapc #'forget-layout (c2mop:class-direct-subclasses class))" "nil"
  redefinition)
 ("a default is shared" "metaclass"
  "(copy-seq (field-default field))" "(field-default field)"
  defaults-are-not-shared)
 ("an ordinary slot reads as a field" "metaclass"
  "((null field) (call-next-method))" "((null field) nil)"
  unbound-ordinary-slots)
 ("a string runs over the end of its line" "tokenizer"
  "(or (member char '(nil #\\Newline))" "(or (null char)"
  schemas-are-judged-as-protoc-does)
 ("a string before CR LF ends one column later" "tokenizer"
  "(and (char= char (code-char 13)) (eql (look scanner 1) #\\Newline))" "nil"
  line-ends-do-not-matter)
 ("a carriage return stays in a comment" "tokenizer"
  "(remove 13 (subseq (scanner-octets scanner) start end))" "(subseq (scanner-octets scanner) start end)"
  line-ends-do-not-matter)
 ("a huge exponent is worked out" "tokenizer"
  "((> size 400) :infinity)" "((> size 400) 0)"
  tokens-have-their-values)
 ("a number may be followed by a letter" "tokenizer"
  "(or (identifier-character-p next) (char= next #\\.))" "(char= next #\\.)"
  schemas-are-judged-as-protoc-does)
 ("a number has no limit" "tokenizer"
  "(when (> (+ (length whole) (length fraction)) +max-number-length+)" "(when nil"
  bad-tokens-are-refused)
 ("half a surrogate pair is a character" "tokenizer"
  "(or (<= #xD800 code #xDFFF) (> code #x10FFFF))" "(> code #x10FFFF)"
  bad-tokens-are-refused)
 ("columns count from 0" "tokenizer"
  "(1+ (- (scanner-position scanner) (scanner-line-start scanner)))" "(- (scanner-position scanner) (scanner-line-start scanner))"
  positions-count-octets)
 ("a detached comment is used" "tokenizer"
  "(setf comment nil)))
                 (advance" "nil))
                 (advance"
  comments-find-their-declaration)
 ("a comment on the next line is always the next token's" "tokenizer"
  "(= line (1+ last-line))" "nil"
  comments-find-their-declaration)
 ("messages nest without a limit" "parser"
  "(when (>= (incf (parser-depth parser)) +max-schema-depth+)" "(when (progn (incf (parser-depth parser)) nil)"
  schemas-have-limits)
 ("option values nest without a limit" "parser"
  "(when (> (incf (parser-depth parser)) +default-max-depth+)" "(when (progn (incf (parser-depth parser)) nil)"
  schemas-have-limits)
 ("a package may have any number of parts" "parser"
  "+max-package-depth+))
" "1000))
"
  schemas-have-limits)
 ("the least int32 is refused" "parser"
  "(unless (<= minimum value maximum)
        (fail-at" "(unless (< minimum value maximum)
        (fail-at"
  schemas-are-judged-as-protoc-does)
 ("an empty oneof is accepted" "parser"
  "(when (eq (message-descriptor-fields message) others)" "(when nil"
  schemas-are-judged-as-protoc-does)
 ("a type can't be called map" "parser"
  "(and (at-p parser \"map\") (before-angle-p parser))" "(at-p parser \"map\")"
  schemas-are-judged-as-protoc-does)
 ("a minus sign is dropped from infinity" "parser"
  "((eq value :infinity) :-infinity)" "((eq value :infinity) :infinity)"
  defaults-have-their-values)
 ("the outermost name wins" "linker"
  "((or (not types-only-p) (message-descriptor-p entry) (enum-descriptor-p entry))
                   (return entry))" "((or (not types-only-p) (message-descriptor-p entry) (enum-descriptor-p entry))
                   (return (or (find-visible schema first files) entry)))"
  names-resolve-innermost-first)
 ("a name is sought further out when its first part is found" "linker"
  "(return (find-visible schema (qualify scope name) files))" "(let ((found (find-visible schema (qualify scope name) files))) (when found (return found)))"
  schemas-are-judged-as-protoc-does)
 ("everything loaded is visible" "linker"
  "(file-descriptor-visible-files (descriptor-file descriptor)) t)" "(all-files schema) t)"
  imports-make-names-visible)
 ("a plain import is public" "linker"
  "(when (eq (import-kind import) :public)" "(when t"
  imports-make-names-visible)
 ("two extensions share a number" "linker"
  "(setf (gethash key (schema-extensions schema)) field)" "nil"
  schemas-are-judged-as-protoc-does)
 ("a path may go up" "linker"
  "'(\"\" \".\" \"..\")" "'(\"\" \".\")"
  missing-files-are-named)
 ("a cycle of imports isn't seen" "linker"
  "((member name (loader-pending loader) :test #'string=)" "(nil"
  cycles-are-refused)
 ("imports nest without a limit" "linker"
  "((>= (length (loader-pending loader)) +default-max-depth+)" "(nil"
  imports-nest-to-a-limit)
 ("a source has no limit" "linker"
  "(when (> (length octets) (loader-max-size loader))" "(when nil"
  schemas-have-limits)
 ("a file has no limit" "linker"
  "(when (> size max-size)" "(when nil"
  schemas-have-limits)
 ("a full name has no limit" "linker"
  "(when (> (length name) +max-name-length+)" "(when nil"
  schemas-have-limits)
 ("what is bundled comes first" "linker"
  "(let ((source (assoc name (loader-sources loader) :test #'string=)))
    (cond " "(let ((source (assoc name (loader-sources loader) :test #'string=)))
    (cond ((bundled-source name))
          "
  sources-come-first)
 ("options come in reverse" "options"
  "(let ((ordered (reverse values)))" "(let ((ordered (copy-list values)))"
  descriptors-match-protoc)
 ("a number too large for a float stays a double's" "options"
  "(if (eq type :double)" "(if t"
  descriptors-match-protoc)
 ("an option may be set twice" "options"
  "(fail-linking descriptor (option-token option) \"Option \\\"~A\\\" is set twice.\"
                                    (written-name option))" "values"
  schemas-are-judged-as-protoc-does)
 ("a oneof's features don't reach its fields" "options"
  "(descriptor-features (field-descriptor-oneof descriptor))" "'()"
  members-of-oneofs-have-features)
 ("an enum in proto3 is closed" "options"
  "(getf (descriptor-features descriptor) name)" "(if (eq name :enum-type) :closed (getf (descriptor-features descriptor) name))"
  schemas-are-judged-as-protoc-does)
 ("a language's features count as the library's" "options"
  "(and key (not (field-descriptor-extendee field)))" "key"
  features-of-languages-are-their-own)
 ("strings can be packed" "options"
  "'(:string :bytes :message :group)" "'(:bytes :message :group)"
  schemas-are-judged-as-protoc-does)
 ("a range may touch the next" "checks"
  "(<= (start item) (end previous))" "(< (start item) (end previous))"
  schemas-are-judged-as-protoc-does)
 ("Protocol Buffers' own numbers are free" "checks"
  "((<= 19000 number 19999)" "((<= 19001 number 19999)"
  schemas-are-judged-as-protoc-does)
 ("a map's keys may be enums" "checks"
  "'(:float :double :bytes :message :group :enum)" "'(:float :double :bytes :message :group)"
  schemas-are-judged-as-protoc-does)
 ("proto3 allows a closed enum" "checks"
  "(closed-enum-p (field-descriptor-reference field)))
           (fail" "nil)
           (fail"
  schemas-are-judged-as-protoc-does)
 ("proto3 extends any message" "checks"
  "(not (option-extension-p field))" "nil"
  proto3-extends-only-options)
 ("names in JSON may clash" "checks"
  "(or (eq (feature message :json-format) :allow)" "(or nil"
  schemas-are-judged-as-protoc-does)
 ("allow_alias needs no alias" "checks"
  "(when (and set-p (not found))" "(when nil"
  schemas-are-judged-as-protoc-does))
