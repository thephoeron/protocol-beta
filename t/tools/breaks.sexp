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
  "(ash value -7)" "(ash value -8)"
  varint-known-answers varints-round-trip)
 ("growing the buffer loses what was written" "writer"
  "(replace new old :start1 start :start2 (writer-start writer))" "nil"
  writer-grows)
 ("the writer has no size limit" "writer"
  "(> (+ (writer-size writer) count) max-size)" "(> (+ (writer-size writer) count) (* 2 max-size))"
  writer-limits)
 ("a nested value's length counts what came before" "writer"
  "(- (writer-size writer) before)" "(writer-size writer)"
  measured-writing)
 ("zigzag is off by one for negative integers" "writer"
  "(1- (* -2 value))" "(* -2 value)"
  zigzag-known-answers signed-integers-round-trip)
 ("half a surrogate pair is written" "writer"
  "(when surrogate" "(when nil"
  surrogates)
 ("only the first half of a pair is a surrogate" "text"
  "(<= #xD800 (char-code char) #xDFFF)" "(<= #xD800 (char-code char) #xDBFF)"
  surrogates)
 ("the last surrogate isn't one" "text"
  "(<= #xD800 (char-code char) #xDFFF)" "(<= #xD800 (char-code char) #xDFFE)"
  surrogates)
 ("all of the vector is text" "text"
  "octets :start start :end end" "octets :start start"
  text-inside-a-vector)
 ("a character that a Lisp doesn't have is read" "text"
  "(and narrow (wide-character-position octets start end))" "nil"
  characters-a-lisp-does-not-have)
 ("U+FFFF is above U+FFFF" "text"
  "#xF0)" "#xEF)"
  characters-a-lisp-does-not-have)
 ("what comes before the text counts" "text"
  "(wide-character-position octets start end))))" "(wide-character-position octets 0 end))))"
  characters-a-lisp-does-not-have)
 ("text starts with a byte order mark" "text"
  ":use-bom nil" ":use-bom t"
  known-text text-round-trips)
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
  "(not (gethash name by-name))" "name"
  unset-fields-read-as-defaults)
 ("setting a member leaves its siblings" "metaclass"
  "(unset-field message other)" "nil"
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
  "((typep default 'vector) (copy-seq default))" "((typep default 'vector) default)"
  defaults-are-not-shared)
 ("an ordinary slot reads as a field" "metaclass"
  "(if (null field)
        (call-next-method)" "(if (null field)
        nil"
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
  schemas-are-judged-as-protoc-does)
 ("an alias takes the later keyword" "enums"
  "(unless (gethash number keywords)
               (setf" "(progn
               (setf"
  enums-are-defined)
 ("a closed enum keeps numbers it doesn't have" "enums"
  "(if (enum-closed-p enum) nil number)" "number"
  unknown-enum-numbers)
 ("a closed enum's unknown numbers are written" "enums"
  "(or (not (enum-closed-p enum)) (gethash value (enum-keywords enum)))" "t"
  enum-values-are-written)
 ("an enum is replaced, not changed" "enums"
  "(or (find-enum name) (make-enum :name name))" "(make-enum :name name)"
  enums-are-redefined)
 ("two fields may share a number" "metaclass"
  "(let ((other (gethash (getf options :number) numbers)))" "(let ((other nil))"
  shared-numbers-are-refused)
 ("an inherited field may share a number" "metaclass"
  "(when other
                   (refuse" "(when nil
                   (refuse"
  shared-numbers-are-refused)
 ("a field may have an initform" "metaclass"
  "((getf options :initfunction)" "(nil"
  wrong-options-are-refused)
 ("a map's keys may be floats" "metaclass"
  "'(:float :double :bytes)" "'(:bytes)"
  wrong-options-are-refused)
 ("an unset repeated field is a new vector each time" "metaclass"
  "(:repeated (setf (field-value message field) (make-values)))" "(:repeated (make-values))"
  repeated-fields-grow)
 ("a zero with implicit presence is written" "fields"
  "((field-implicit-p field) (not (default-value-p field value)))" "((field-implicit-p field) t)"
  explicit-zero-is-written)
 ("a negative zero is left out" "fields"
  "(eql 0 (if (eq (field-type field) :float) (single-bits value) (double-bits value)))"
  "(realp value) (zerop value)"
  explicit-zero-is-written)
 ("a wrong value in a repeated field is dropped" "fields"
  "(not (and (typep value 'sequence) (zerop (length value))))" "(and (typep value 'sequence) (plusp (length value)))"
  wrong-values-are-refused)
 ("unknown fields can be set to anything" "fields"
  "(loop until (reader-done-p reader)
          do (multiple-value-call #'skip-value reader (read-tag reader)))" "reader"
  unknown-fields-can-be-set)
 ("an unknown field loses its tag" "decoder"
  "(save-unknown decoder message (reader-octets reader) start (reader-position reader))"
  "(save-unknown decoder message (reader-octets reader) (1+ start) (reader-position reader))"
  unknown-fields-are-kept)
 ("unknown fields are copied after every piece of a message" "decoder"
  "(when first-p" "(when t"
  time-grows-with-the-size)
 ("unknown fields in several pieces are left in a vector that grows" "decoder"
  "(mapc #'finish-unknown (decoder-growing decoder))" "nil"
  unknown-fields-merge)
 ("a directory is taken for a file" "linker"
  "(and found (pathname-name found) found)" "found"
  missing-files-are-named)
 ("earlier unknown fields are lost when messages merge" "decoder"
  "(or buffer #())" "#()"
  unknown-fields-merge)
 ("an unknown field is reported after it" "decoder"
  "(:error (setf (reader-position reader) start)" "(:error nil"
  unknown-fields-as-the-caller-says)
 ("strict UTF-8 is ignored" "decoder"
  "(or verify-p (decoder-strict-utf-8-p decoder))" "verify-p"
  strings-that-are-not-utf-8)
 ("a field's own check of UTF-8 is ignored" "decoder"
  "(or verify-p (decoder-strict-utf-8-p decoder))" "(decoder-strict-utf-8-p decoder)"
  strings-that-are-not-utf-8)
 ("32-bit numbers aren't cut" "decoder"
  "(:uint32 (varint-32))" "(:uint32 (read-varint reader))"
  numbers-are-cut-to-their-type)
 ("a group doesn't count as nesting" "decoder"
  "((field-delimited-p field)
           (descend reader)" "((field-delimited-p field)
           (incf (reader-depth-left reader) 0)"
  decoding-has-limits)
 ("a group ends with any number" "decoder"
  "(when (eql number group)" "(when group"
  groups-have-ends)
 ("a group may be cut short" "decoder"
  "(if group
            (fail reader 'truncated-input)
            (return))" "(return)"
  groups-have-ends)
 ("packed numbers are unknown to an unpacked field" "decoder"
  "((and (= wire-type +length-delimited+) (packable-field-p field))" "((and (field-packed-p field) (= wire-type +length-delimited+) (packable-field-p field))"
  both-forms-are-read)
 ("packed values run past their length" "decoder"
  "(setf (reader-end reader) (+ (reader-position reader) length))
    (loop" "(setf (reader-end reader) (min end (+ (reader-position reader) length 1)))
    (loop"
  both-forms-are-read)
 ("the first member of a oneof stays set" "decoder"
  "(when (field-oneof field)
                   (clear-oneof-siblings message (field-name field)))" "nil"
  oneof-on-the-wire)
 ("messages replace instead of merging" "decoder"
  "(if old
        (read-submessage" "(if nil
        (read-submessage"
  last-value-wins)
 ("an entry with a bad key is dropped" "decoder"
  "(and known-p (not (typep key 'octets)))" "known-p"
  entries-that-do-not-fit)
 ("required fields inside a map aren't checked" "decoder"
  "(:map (loop for element being the hash-values of value
                      do (funcall function element)))" "(:map nil)"
  required-fields)
 ("integers aren't checked" "encoder"
  "((:int32 :sint32 :sfixed32) (typep value '(signed-byte 32)))"
  "((:int32 :sint32 :sfixed32) (integerp value))"
  wrong-values-are-refused)
 ("any value is a boolean" "encoder"
  "(unless (member value '(t nil))" "(unless t"
  wrong-values-are-refused)
 ("a message of another class is written" "encoder"
  "(unless (typep value (field-referent field))" "(unless (typep value 'message)"
  wrong-values-are-refused)
 ("repeated values are written backwards" "encoder"
  "(aref vector index)" "(aref vector (- (length vector) index 1))"
  known-encodings)
 ("entries keep the order of the table" "encoder"
  "        #'key-before-p))" "        (constantly nil)))"
  keys-are-sorted)
 ("keys are sorted downwards" "encoder"
  "(nreverse (sorted-keys writer table))" "(sorted-keys writer table)"
  keys-are-sorted)
 ("two members of a oneof are written" "encoder"
  "(when (member oneof oneofs)" "(when nil"
  two-members-are-refused)
 ("a missing required field is written as nothing" "encoder"
  "(and check-p (eq (field-label field) :required))" "nil"
  required-fields)
 ("a group nests without a limit" "encoder"
  "(call-nested writer (lambda (writer) (write-fields writer value check-p)))" "(write-fields writer value check-p)"
  encoding-has-limits)
 ("acronyms are split" "names"
  "(and (< (1+ index) (length word)) (lower-case-p (char word (1+ index))))" "t"
  names-become-lisp-names)
 ("a symbol of Common Lisp is redefined" "names"
  "(when (eq (symbol-package symbol) (find-package '#:common-lisp))" "(when nil"
  common-lisp-is-left-alone)
 ("two names become one quietly" "names"
  "          do (when other
" "          do (when nil
"
  clashing-names-are-refused)
 ("proto2's text is verified" "classes"
  "(not (eq (feature field :utf8-validation) :verify))" "nil"
  options-follow-the-schema)
 ("what is imported for options is loaded" "classes"
  "(unless (eq (import-kind import) :option)" "(unless nil"
  imports-are-loaded)
 ;; Extensions, MessageSets and merging
 ("a list in an option may hold a list" "parser"
  "(and message-value-p (not element-p) (skip-p parser #\\[))" "(and message-value-p (skip-p parser #\\[))"
  schemas-are-judged-as-protoc-does)
 ("a tag of six octets is accepted" "reader"
  "(<= (- (reader-position reader) start) 5)" "(<= (- (reader-position reader) start) 6)"
  bad-tags)
 ("a tag of five octets is refused" "reader"
  "(<= (- (reader-position reader) start) 5)" "(<= (- (reader-position reader) start) 4)"
  bad-tags)
 ("an extension of a subclass doesn't hide an inherited one" "metaclass"
  "(unless (gethash (field-name extension) extensions)" "(progn"
  subclasses-have-extensions)
 ("a MessageSet may have fields" "metaclass"
  "(when (and fields (some #'class-message-set ancestors))" "(when nil"
  bad-extensions-are-refused)
 ("a class below a MessageSet isn't one" "metaclass"
  ":message-set-p (some #'class-message-set ancestors)" ":message-set-p (class-message-set class)"
  subclasses-have-extensions)
 ("the class option of a MessageSet is always true" "metaclass"
  "(value (option) (if (consp option) (first option) option))" "(value (option) option)"
  subclasses-have-extensions)
 ("an extension keeps its value when it is unset" "metaclass"
  "(remhash (field-name field) (message-extensions message))" "nil"
  extensions-have-values)
 ("a redefined extension stays as it was" "fields"
  "(append (remove name old :key #'field-name)
                  (list" "(append old (list"
  unknown-extensions-are-kept)
 ("a class forgets nothing when it gets an extension" "fields"
  "    (forget-layout class)
    (handler-bind" "    (handler-bind"
  unknown-extensions-are-kept)
 ("a refused extension stays" "fields"
  "(setf (class-extensions class) old)" "nil"
  bad-extensions-are-refused)
 ("a required extension is accepted" "fields"
  "(when (eq (getf options :label) :required)" "(when nil"
  bad-extensions-are-refused)
 ("an extension of a MessageSet may hold anything" "fields"
  "(when (and set-p (not (and (eq (getf options :label :optional) :optional)" "(when (and nil (not (and (eq (getf options :label :optional) :optional)"
  bad-extensions-are-refused)
 ("an extension of a MessageSet has one number too many" "fields"
  "(- (ash 1 31) 2)" "(- (ash 1 31) 1)"
  bad-extensions-are-refused)
 ("a schema's extensions of a MessageSet may hold anything" "checks"
  "(and (singular-p field) (eq (field-descriptor-type field) :message))" "t"
  schemas-are-judged-as-protoc-does)
 ("extensions inside messages are left out" "classes"
  "(mapc function (message-descriptor-extensions message))" "nil"
  extensions-come-from-schemas)
 ("extensions outside messages are left out" "classes"
  "(mapc function (file-descriptor-extensions file))" "nil"
  extensions-come-from-schemas)
 ("a clash of extensions has no place in the schema" "classes"
  "(invalid-field-definition (condition)
                          (fail-linking extension" "(invalid-field-definition (condition)
                          (fail-linking nil"
  clashing-extensions-are-refused)
 ("an item of a MessageSet has its message as field 4" "encoder"
  "(write-tag writer 3 +length-delimited+)" "(write-tag writer 4 +length-delimited+)"
  extensions-come-from-schemas)
 ("the last number of an item counts" "decoder"
  "(= wire-type +varint+) (null type-id))" "(= wire-type +varint+))"
  message-sets-are-read)
 ("the last message of an item counts" "decoder"
  "(= wire-type +length-delimited+) (null start))" "(= wire-type +length-delimited+))"
  message-sets-are-read)
 ("an item may end with any number" "decoder"
  "(cond ((and (= number 1) (= wire-type +group-end+))" "(cond ((= wire-type +group-end+)"
  broken-items-are-refused)
 ("a second item replaces the first" "decoder"
  "(or (and (field-bound-p message field) (field-value message field))
                                (new-message decoder (field-referent field)))" "(new-message decoder (field-referent field))"
  message-sets-are-read)
 ("the message of an item may run on" "decoder"
  "(call-within reader (- value-end value-start)" "(call-within reader (- (reader-end reader) value-start)"
  broken-items-are-refused)
 ("merging shares messages" "merge"
  "(merge-message (make-instance (message-class-of value)) value)" "value"
  merged-messages-share-nothing)
 ("merging shares text" "merge"
  "(copy-seq value)" "value"
  merged-messages-share-nothing)
 ("merging replaces messages" "merge"
  "(cond (old (merge-message old value))" "(cond (nil (merge-message old value))"
  merging-follows-the-rules)
 ("merging leaves the other members of a oneof" "merge"
  "(when (field-oneof field)" "(when nil"
  merging-follows-the-rules)
 ("merging copies fields that aren't set" "merge"
  "(when (set-p source field)" "(when (field-bound-p source field)"
  merging-follows-the-rules)
 ("merging drops unknown fields" "merge"
  "(when octets" "(when nil"
  merging-follows-the-rules)
 ("messages of different classes merge" "merge"
  "(unless (eq (message-class-of source) class)" "(unless t"
  merging-follows-the-rules)
 ;; Schemas as source
 ("a default isn't checked" "metaclass"
  "(null (ignore-errors (list (scalar-default field-type default))))" "nil"
  wrong-options-are-refused)
 ("a default stays as it was given" "metaclass"
  "(scalar-default field-type default)
                             default)" "default default)"
  defaults-are-values)
 ("a stranger's package is used" "names"
  "((or chosen-p (member name *schema-packages* :test #'string=)) package)" "(t package)"
  source-makes-packages-with-care)
 ("a chosen package is refused" "names"
  "((or chosen-p (member name *schema-packages* :test #'string=)) package)" "((member name *schema-packages* :test #'string=) package)"
  source-makes-packages-with-care)
 ("names in a package aren't exported" "names"
  "(when (eq (symbol-package symbol) package)
      (export symbol package))" "nil"
  source-makes-packages-with-care schemas-become-classes)
 ("a slot loses its documentation" "source"
  "(getf slot :documentation)" "nil"
  source-is-readable)
 ("an enum loses its documentation" "source"
  "'ensure-enum name numbered closed schema-name names json-names documentation"
  "'ensure-enum name numbered closed schema-name names json-names nil"
  source-is-readable)
 ("a closed enum becomes open" "source"
  "'ensure-enum name numbered closed schema-name names json-names documentation"
  "'ensure-enum name numbered nil schema-name names json-names documentation"
  source-defines-the-same)
 ("a name in an extension is evaluated" "source"
  "(unless (constantp value)" "(unless t"
  source-defines-the-same)
 ("source is written without its extensions" "source"
  "(setf extensions (nreverse extensions))" "(setf extensions '())"
  source-defines-the-same)
 ("a MessageSet is written as an ordinary message" "source"
  "'message-class message-set schema-name reserved-names documentation"
  "'message-class nil schema-name reserved-names documentation"
  source-defines-the-same)
 ("a string in source isn't escaped" "source"
  "(string (prin1 value stream))" "(string (format stream \"\\\"~A\\\"\" value))"
  source-is-readable)
 ("NaN is written as a float" "source"
  "(if (eq kind :finite)" "(if t"
  source-defines-the-same)
 ("what is defined elsewhere is defined again" "classes"
  "(member (descriptor-name file) without :test #'string=)" "nil"
  source-can-leave-out-imports)
 ;; Schemas in systems
 ("a component defines what one before it does" "asdf"
  "(copy-list (first (last-names schema)))" "nil"
  systems-have-schemas)
 ("what a module depends on is forgotten" "asdf"
  "(loop for part = component then (asdf:component-parent part)
            while part" "(loop for part = component then nil
            while part"
  systems-have-schemas)
 ("a change to an imported schema goes unnoticed" "asdf"
  "(import-paths component (second (last-names component)))" "nil"
  systems-have-schemas)
 ("the first directory is the only one" "asdf"
  "                   :directories (roots component)" "                   :directories (list (first (roots component)))"
  systems-have-schemas)
 ("packages chosen for a schema are ignored" "asdf"
  ":packages (schema-file-packages component)" ":packages nil"
  systems-have-schemas)
 ("a class keeps a name that it had before" "metaclass"
  "(remhash old *message-types*)" "nil"
  schema-names-find-classes)
 ("a class isn't found by its name" "metaclass"
  "(setf (gethash name *message-types*) class)" "nil"
  schema-names-find-classes)
 ("any schema name of a class is taken" "metaclass"
  "(or (null name) (name-p name))" "t"
  schema-names-find-classes)
 ("a field's own name in JSON is lost" "classes"
  "(list :json-name (json-name field))" "'()"
  source-is-readable)
 ("a field's name in the schema is lost" "classes"
  "(list :schema-name (descriptor-name field))" "'()"
  source-is-readable)
 ("an enum value's name in the schema is lost" "classes"
  "unless (equal (gethash keyword names) (list (default-value-name keyword)))" "unless t"
  source-is-readable)
 ("the library's own classes are defined again" "classes"
  "(remove-if (lambda (file) (shipped-p naming file)) files)" "files"
  systems-have-schemas)
 ("the library's own classes stand in for a package that was chosen" "classes"
  "(eq (file-package file (naming-packages naming)) (find-package '#:google.protobuf))" "t"
  shipped-classes-stay)
 ("a Timestamp counts from another day" "well-known"
  "(- time +unix-epoch+)" "(- time 2208902400)"
  timestamps-are-universal-times)
 ("a Timestamp may be before the year 1" "well-known"
  "(integer ,+minimum-timestamp+ ,+maximum-timestamp+)" "(integer * ,+maximum-timestamp+)"
  timestamps-are-universal-times)
 ("a Timestamp may be after 9999" "well-known"
  "(integer ,+minimum-timestamp+ ,+maximum-timestamp+)" "(integer ,+minimum-timestamp+ *)"
  timestamps-are-universal-times)
 ("a Timestamp may have a whole second of nanoseconds" "well-known"
  "(integer 0 (,+nanoseconds+))" "(integer 0 ,+nanoseconds+)"
  timestamps-are-universal-times)
 ("a Duration may be of any length" "well-known"
  "(integer ,(- +maximum-duration+) ,+maximum-duration+)" "integer"
  durations-have-limits)
 ("a Duration may have a whole second of nanoseconds" "well-known"
  "`(integer (,(- +nanoseconds+)) (,+nanoseconds+))" "`(integer ,(- +nanoseconds+) ,+nanoseconds+)"
  durations-have-limits)
 ("the parts of a Duration may have two signs" "well-known"
  "(minusp (* seconds nanoseconds))" "nil"
  durations-have-limits)
 ("a Duration's nanoseconds are cut off" "well-known"
  "(round (* (rational duration) +nanoseconds+))" "(truncate (* (rational duration) +nanoseconds+))"
  durations-have-limits)
 ("infinity is made a Duration" "well-known"
  "(eq (classify-float duration) :finite)" "t"
  durations-have-limits)
 ("an empty Value means null" "well-known"
  "((nil) (refuse-value message \"a Value has to hold something\"))
      (1 :null)" "((nil 1) :null)"
  values-are-told-apart)
 ("a Struct's keys may be numbers" "well-known"
  "(unless (stringp key)" "(unless t"
  values-are-told-apart)
 ("a string is made a ListValue" "well-known"
  "(and (vectorp values) (not (stringp values)))" "(vectorp values)"
  values-are-told-apart)
 ("a wrapper takes octets for a string" "well-known"
  "(scalar-default type value t)" "(scalar-default type value)"
  wrappers-hold-values)
 ("a path of a FieldMask may be anything" "well-known"
  "(and (listp paths) (every #'stringp paths))" "(listp paths)"
  field-masks-are-paths)
 ("a type URL needs no slash" "well-known"
  "(and slash (< (1+ slash) (length url)) (subseq url (1+ slash)))"
  "(let ((slash (or slash -1))) (and (< (1+ slash) (length url)) (subseq url (1+ slash))))"
  unknown-types-stay-packed)
 ("a type URL's name starts after its first slash" "well-known"
  "(position #\\/ url :from-end t)" "(position #\\/ url)"
  unknown-types-stay-packed)
 ("UNPACK-ANY ignores its options" "well-known"
  "(apply #'decode-message (any-class any) (numbered-value any 2) options)"
  "(progn options (decode-message (any-class any) (numbered-value any 2)))"
  any-holds-a-message)
 ("the text's size isn't limited" "text-reader"
  "(and max-size (> (length text) max-size))" "nil"
  json-has-limits)
 ("lines are counted from 0" "text-reader"
  "(1+ (count #\\Newline text :end position))" "(count #\\Newline text :end position)"
  json-is-strict)
 ("columns are counted from the start of the text" "text-reader"
  "(- position (or line-end -1))" "(1+ position)"
  json-is-strict)
 ("a field may come twice" "text-reader"
  "(when (gethash key seen)" "(when nil"
  json-fields)
 ("two members of a oneof may come" "text-reader"
  "(or (field-oneof field) field)" "field"
  json-fields)
 ("an integer may be out of range" "text-reader"
  "(if (integer-fits-p value type) value (refuse))" "value"
  json-numbers)
 ("a fraction is rounded to an integer" "text-reader"
  "(unless (integerp value)
                    (fail-text reader \"The type ~(~A~) needs an integer\" type))"
  "(setf value (round value))"
  json-numbers)
 ("null counts as a value" "decode-json"
  "(eq (well-known-kind (field-referent field)) :value)" "t"
  json-null)
 ("null isn't a value of a Value" "decode-json"
  "(eq (well-known-kind (field-referent field)) :value)" "nil"
  json-null)
 ("a key of a map may come twice" "decode-json"
  "(when (nth-value 1 (gethash key table))" "(when nil"
  json-values-are-read json-lists-and-maps)
 ("a field is found by the name of an extension" "decode-json"
  "(layout-extension-names layout)" "(layout-schema-names layout)"
  json-fields)
 ("an unknown name of an enum is skipped quietly" "decode-json"
  "((eq (reader-unknown-fields reader) :discard) :unknown)" "(t :unknown)"
  json-enums)
 ("the time isn't checked" "decode-json"
  "(funcall check string seconds nanoseconds)" "nil"
  json-times-are-checked)
 ("a missing required field is fine in JSON" "decode-json"
  "(when check-required" "(when nil"
  json-refuses-wrong-values)
 ("a date's day isn't checked" "json-forms"
  "(<= 1 day (month-days year month))" "(<= 1 day 31)"
  json-times-are-checked)
 ("every fourth year is a leap year" "json-forms"
  "(or (plusp (mod year 100)) (zerop (mod year 400)))" "t"
  json-times-are-checked)
 ("a time zone counts the wrong way" "json-forms"
  "(char= sign #\\+) 60 -60)" "(char= sign #\\-) 60 -60)"
  json-times-are-checked)
 ("a time zone may be a day ahead" "json-forms"
  "(< hours 24)" "t"
  json-times-are-checked)
 ("a leap second is taken" "json-forms"
  "(< second 60)" "(<= second 60)"
  json-times-are-checked)
 ("nanoseconds may have ten digits" "json-forms"
  "(<= 1 count 9)" "(<= 1 count 10)"
  json-times-are-checked)
 ("a fraction of a second has as many digits as it needs" "json-forms"
  "((zerop (mod nanoseconds 1000)) (values 6 1000))" "((zerop (mod nanoseconds 1000)) (values 5 10000))"
  json-durations)
 ("a short negative duration loses its sign" "json-forms"
  "(or (minusp seconds) (minusp nanoseconds))" "(minusp seconds)"
  json-durations)
 ("a path that wouldn't come back is written" "json-forms"
  "(and (equal path (snake-path camel)) camel)" "camel"
  json-field-masks)
 ("a path may be empty" "json-forms"
  "(string/= path \"\")" "t"
  json-field-masks)
 ("a tie between two floats isn't read as the even one" "digits"
  "(even-p (evenp bits))" "(even-p (oddp bits))"
  floats-have-the-fewest-digits)
 ("a power of two has neighbours as far on both sides" "digits"
  "(and (zerop fraction) (> exponent 1))" "nil"
  floats-have-the-fewest-digits)
 ("the last digit isn't rounded" "digits"
  "(or (not high-p) (< (* 2 rest) s))" "t"
  floats-have-the-fewest-digits)
 ("a large number is written with its zeros" "digits"
  "(<= count power 21)" "(<= count power 22)"
  floats-have-the-fewest-digits)
 ("a small number is written with its zeros" "digits"
  "(< -6 power 1)" "(< -7 power 1)"
  floats-have-the-fewest-digits)
 ("an integer of 64 bits has no quotes" "encode-json"
  "(member type '(:int64 :uint64 :sint64 :fixed64 :sfixed64))" "(member type '(:uint64 :sint64 :fixed64 :sfixed64 :int32))"
  json-fields)
 ("a number that an enum names is written as a number" "encode-json"
  "(if (keywordp value) value (gethash number (enum-keywords enum)))" "(and (keywordp value) value)"
  json-enums)
 ("an infinite Value is written" "encode-json"
  "(not (eq (classify-bits *double-format* (real-bits writer value :double)) :finite))" "nil"
  json-refuses-wrong-values)
 ("every field is written with its default" "encode-json"
  "(and (field-implicit-p field) (not (eq (resolve-field field) :message)))" "(not (eq (resolve-field field) :message))"
  json-defaults)
 ("JSON nests without a limit" "encode-json"
  "(call-nested writer (lambda (writer)
                          (declare (ignore writer))"
  "(funcall (lambda ()"
  json-refuses-wrong-values)
 ;; The text format
 ("a comment goes on past its line" "text-forms"
  "(position #\\Newline (reader-text reader)
                                      :start (reader-position reader) :end (reader-end reader))"
  "nil"
  text-gaps)
 ("a colon can be left out before a number" "decode-text"
  "(when (and needed-p (not colon-p))" "(when nil"
  text-gaps)
 ("no comma or semicolon ends a field" "decode-text"
  "(or (take-char-p reader #\\,) (take-char-p reader #\\;))" "(take-char-p reader #\\,)"
  text-gaps)
 ("an octal number is read as decimal" "text-forms"
  "(values 8 (1+ start))" "(values 10 (1+ start))"
  text-integers)
 ("a number can run into a word" "text-forms"
  "(and next (or (identifier-character-p next) (char= next #\\.)))" "(and next (char= next #\\.))"
  text-integers)
 ("a number has as many points as it likes" "text-forms"
  "(or (identifier-character-p next) (char= next #\\.))" "(identifier-character-p next)"
  text-integers)
 ("a real is cut to an integer" "decode-text"
  "(when (eq kind :float)" "(when nil"
  text-integers)
 ("a point alone is a number" "text-forms"
  "(or (and (= start whole-end) (= fraction fraction-end))
                 (and exponent (= exponent-digits exponent-end)))"
  "(and exponent (= exponent-digits exponent-end))"
  text-integers)
 ("an exponent can have no digits" "text-forms"
  "(or (and (= start whole-end) (= fraction fraction-end))
                 (and exponent (= exponent-digits exponent-end)))"
  "(and (= start whole-end) (= fraction fraction-end))"
  text-integers)
 ("a hexadecimal number has no limit" "text-forms"
  "((> (- stop start) +max-number-length+) (values :infinity stop))" "((> (- stop start) +max-number-length+) (values 0 stop))"
  text-integers)
 ("a decimal number has no limit" "text-forms"
  "(if (> (- number-end start) +max-number-length+)" "(if nil"
  text-integers)
 ("a negative number passes for an unsigned one" "decode-text"
  "(when (and minus-p (member type '(:uint32 :uint64 :fixed32 :fixed64)))" "(when nil"
  text-integers)
 ("a minus sign is lost" "decode-text"
  "(number-as reader type (if minus-p (negated value) value))" "(number-as reader type value)"
  text-integers)
 ("an f isn't stepped over" "text-forms"
  "(if suffix-p (1+ number-end) number-end)" "number-end"
  text-reals)
 ("a hexadecimal number passes for a real" "decode-text"
  "(when (eq kind :radix)" "(when nil"
  text-reals)
 ("a number too small loses its sign" "text-reader"
  "((eql value 0) :-zero)" "((eql value 0) 0)"
  text-reals)
 ("a number too large is positive" "decode-text"
  "(single-bits (if minus-p :-infinity :infinity))" "(single-bits :infinity)"
  text-reals)
 ("a double too large is positive" "decode-text"
  "(double-bits (if minus-p :-infinity :infinity))" "(double-bits :infinity)"
  text-reals)
 ("infinity has to be in small letters" "text-forms"
  ":test #'string-equal" ":test #'string="
  text-reals)
 ("any number but zero is true" "decode-text"
  "(1 t)
                 (t (fail-text-at reader start \"This is neither true nor false\"))"
  "(t t)"
  text-booleans-and-enums)
 ("an enum has no numbers" "decode-text"
  "(number-value enum (read-text-integer reader :int32))" "(fail-text reader \"A word\")"
  text-booleans-and-enums)
 ("only the first part of a string counts" "text-forms"
  "(loop while (member (skip-gaps reader) '(#\\\" #\\'))
          do (read-text-literal reader parts))"
  "(read-text-literal reader parts)"
  text-strings)
 ("an octal escape sequence takes two digits" "text-forms"
  "(read-digits reader 8 1 3)" "(read-digits reader 8 1 2)"
  text-strings)
 ("a hexadecimal escape sequence takes three digits" "text-forms"
  "(read-digits reader 16 1 2)" "(read-digits reader 16 1 3)"
  text-strings)
 ("a short escape sequence is taken" "text-forms"
  "(unless (and value (>= (- stop start) minimum))" "(unless value"
  text-strings)
 ("half of a surrogate pair is a character" "text-forms"
  "(when (or (<= #xD800 code #xDFFF) (> code #x10FFFF))" "(when (> code #x10FFFF)"
  text-strings)
 ("a string goes on past its line" "text-forms"
  "(char= char #\\\\) (char= char #\\Newline)" "(char= char #\\\\)"
  text-strings)
 ("a string can hold a NUL" "text-forms"
  "(char= char #\\Newline)
                                        (zerop (char-code char)))" "(char= char #\\Newline))"
  text-strings)
 ("the octets of a string come out of order" "text-forms"
  "(t (flush-characters reader parts)
           (vector-push-extend" "(t (unless (string-parts-octets parts) (flush-characters reader parts))
           (vector-push-extend"
  text-strings)
 ("one kind of bracket closes the other" "decode-text"
  "(#\\< #\\>)" "(#\\< #\\})"
  text-messages)
 ("the end closes a message" "decode-text"
  "((null char) (fail-text reader \"Expected \\\"~A\\\" but found the end\" close))" "((null char) (return))"
  text-messages)
 ("a field can have two values" "decode-text"
  "(mark-seen reader seen field)
               (setf (reader-position reader) value-start)" "(setf (reader-position reader) value-start)"
  text-messages)
 ("a list can end in a comma" "decode-text"
  "        (fail-text reader \"Expected \\\",\\\" or \\\"]\\\" but found ~A\" (char-text (next-char reader))))
      (skip-gaps reader)"
  "        (fail-text reader \"Expected \\\",\\\" or \\\"]\\\" but found ~A\" (char-text (next-char reader))))
      (skip-gaps reader)
      (when (take-char-p reader #\\]) (return))"
  text-lists)
 ("a list replaces what came before" "decode-text"
  "((take-char-p reader #\\[) (read-text-list reader #'read-one))"
  "((take-char-p reader #\\[) (unset-field message field) (read-text-list reader #'read-one))"
  text-lists)
 ("an entry can have two keys" "decode-text"
  "(when key-p
                    (refuse-second start))" ""
  text-maps)
 ("an entry can have two values" "decode-text"
  "(when value-p
                    (refuse-second start))" ""
  text-maps)
 ("an entry without a key has NIL for one" "decode-text"
  "(if key-p key (type-default (field-key-type field)))" "key"
  text-maps)
 ("an entry without a value has NIL for one" "decode-text"
  "(if value-p value (value-default value-field))" "value"
  text-maps)
 ("a group has the name of its field" "decode-text"
  "(when (and (field-delimited-p field) (eq (resolve-field field) :message))" "(when nil"
  text-groups)
 ("any field written as a group has the name of its type" "decode-text"
  "(string= (string-downcase (subseq type (1+ dot))) (field-schema-name field))" "t"
  text-groups)
 ("a group's name can be in any case" "decode-text"
  "(and field (equal name (group-name class field)) field)" "field"
  text-groups)
 ("an extension is found without brackets" "decode-text"
  "(or (gethash name names)" "(or (gethash name names) (gethash name (layout-extension-names (class-layout class)))"
  text-extensions)
 ("a name in brackets can have white space nowhere" "text-forms"
  "(loop for char = (skip-gaps reader)" "(loop for char = (next-char reader)"
  text-extensions)
 ("a name in brackets can have an empty part" "text-forms"
  "(plusp (length part))
                       (ascii-letter-p (char part 0))" "(or (zerop (length part)) (ascii-letter-p (char part 0)))"
  text-extensions)
 ("a type URL can start with a slash" "text-forms"
  "(char/= (char name 0) #\\/)" "t"
  text-any)
 ("a type URL can have half an escape sequence" "text-forms"
  "always (and (hexadecimal-weight (char name (+ index 1)))
                                    (hexadecimal-weight (char name (+ index 2))))" "always (hexadecimal-weight (char name (+ index 1)))"
  text-any)
 ("an Any can have two messages" "decode-text"
  "(dolist (field fields)
      (mark-seen reader seen field))" "(progn fields seen)"
  text-any)
 ("a message in an Any can lack a required field" "text-reader"
  "(when (reader-check-required-p reader)" "(when nil"
  text-any)
 ("an Any with unknown fields loses them" "encode-text"
  ":unknown-fields :error" ""
  text-any)
 ("an Any is expanded under a URL that can't be read" "encode-text"
  "(every #'url-character-p url)" "t"
  text-any)
 ("a reserved name is an error" "decode-text"
  "(member name (layout-reserved-names layout) :test #'string=)" "nil"
  text-ignored-fields)
 ("unknown fields are always ignored" "decode-text"
  "(if (or ignored-p (eq (reader-unknown-fields reader) :discard))" "(if t"
  text-ignored-fields)
 ("an ignored word can be negative" "decode-text"
  "((and minus-p (not (special-number word)))" "(nil"
  text-ignored-fields)
 ("an ignored value needs no colon" "decode-text"
  "(if (and colon-p (not (member (next-char reader) '(#\\{ #\\<))))" "(if (not (member (next-char reader) '(#\\{ #\\<)))"
  text-ignored-fields)
 ("messages in a text nest without a limit" "decode-text"
  "(descend reader)
    (read-text-members" "(incf (reader-depth-left reader))
    (read-text-members"
  text-has-limits)
 ("a message on one line has no space before its brace" "encode-text"
  "(unless (writer-empty-p writer)
    (write-break writer))" ""
  text-layout)
 ("an empty message has a line inside" "encode-text"
  "(unless (writer-empty-p writer)
    (write-break writer))" "(write-break writer)"
  text-layout)
 ("a text starts with an empty line" "encode-text"
  "(unless (and (writer-empty-p writer)
               (= (writer-depth-left writer) (writer-max-depth writer)))
    (write-break writer))" "(write-break writer)"
  text-layout)
 ("an octal escape sequence has as few digits as it can" "encode-text"
  "\\\\~3,'0O" "\\\\~O"
  text-strings-are-escaped)
 ("the octets of a string are written though it has to be UTF-8" "encode-text"
  "(and (not verify-p) (octets-p value))" "(octets-p value)"
  text-refuses-wrong-values)
 ("unknown octets are never taken for a message" "encode-text"
  "(and (plusp guesses) (plusp (writer-depth-left writer)) (fields-p octets))" "nil"
  text-unknown-fields)
 ("unknown octets are taken for messages without a limit" "encode-text"
  "(1- guesses)" "guesses"
  text-unknown-fields)
 ("no unknown octets are a message" "encode-text"
  "(and (plusp (length octets))
       (handler-case" "(progn
       (handler-case"
  text-unknown-fields)
 ("a MessageSet's extension has its own name" "decode-text"
  "(or (and (layout-message-set-p layout)" "(or (and nil"
  text-message-set)
 ("the reserved names of the classes above don't count" "metaclass"
  "(reduce #'append ancestors :key #'class-reserved-names)" "(class-reserved-names class)"
  reserved-names-are-checked)
 ("reserved names can be anything" "metaclass"
  "(unless (and (listp option) (every #'stringp option))" "(unless t"
  reserved-names-are-checked)
 ("a type URL can be anything" "encode-json"
  "(unless (stringp url)" "(unless t"
  wrong-values-are-encode-errors)
 ("the nanoseconds of a Duration can be anything" "well-known"
  "(typep nanoseconds `(integer (,(- +nanoseconds+)) (,+nanoseconds+)))" "(< (abs nanoseconds) +nanoseconds+)"
  wrong-values-are-encode-errors)
 ("the paths of a FieldMask can be anything" "encode-json"
  "(and (stringp path) (camel-path path))" "(camel-path path)"
  wrong-values-are-encode-errors)
 ("a custom option passes for Google's of that name" "options"
  "(if (field-descriptor-extendee field)
      (format nil \"(~A)\" (descriptor-full-name field))" "(if nil
      (format nil \"(~A)\" (descriptor-full-name field))"
  schemas-are-judged-as-protoc-does)
 ("a doubled underscore passes" "editions"
  "(not (alpha-char-p (char name (1+ position)))))))" "(char= #\\_ (char name (1+ position))))))"
  schemas-are-judged-as-protoc-does)
 ("a capital letter passes in lower_snake_case" "editions"
  "(some #'upper-case-p name)" "nil"
  schemas-are-judged-as-protoc-does)
 ("a name may start with an underscore" "editions"
  "((not (alpha-char-p (char name 0))) \"should start with a letter\")" ""
  schemas-are-judged-as-protoc-does)
 ("a type may start with a small letter" "editions"
  "(not (upper-case-p (char name 0)))" "nil"
  schemas-are-judged-as-protoc-does)
 ("a field may be called descriptor" "editions"
  "(string= name \"descriptor\")" "(string= name \"\")"
  schemas-are-judged-as-protoc-does)
 ("clear_x passes" "editions"
  "(\"clear_\" \"\")" "" schemas-are-judged-as-protoc-does)
 ("x_value passes" "editions"
  "(\"\" \"_value\")" "" schemas-are-judged-as-protoc-does)
 ("a collision with a oneof passes" "editions"
  "(append (message-descriptor-fields message)
                                (message-descriptor-oneofs message))" "(message-descriptor-fields message)"
  schemas-are-judged-as-protoc-does)
 ("collisions matter in Edition 2024 too" "editions"
  "(eq (feature descriptor :enforce-naming-style) :style2026)" "t"
  schemas-are-judged-as-protoc-does)
 ("an extension is checked beside its neighbours, not its message's fields" "editions"
  "(or (and (field-descriptor-p descriptor)
                                                               (field-descriptor-extendee descriptor))
                                                          (descriptor-parent descriptor))"
  "(or (and (message-descriptor-p (descriptor-parent descriptor))
                                                               (descriptor-parent descriptor))
                                                          (make-message-descriptor))"
  schemas-are-judged-as-protoc-does)
 ("the style can't be turned off" "editions"
  "(unless (eq (feature descriptor :enforce-naming-style) :style-legacy)" "(progn"
  schemas-are-judged-as-protoc-does)
 ("the limits can't be turned off" "editions"
  "(and (> count limit)
             (eq (feature descriptor :enforce-proto-limits) :proto-limits2026))" "(> count limit)"
  edition-2026-limits-declarations)
 ("1501 fields pass" "editions" "1500" "1501" edition-2026-limits-declarations)
 ("1000 oneofs are too many" "editions" "1000" "999" edition-2026-limits-declarations)
 ("1201 fields of a oneof pass" "editions" "1200" "1201" edition-2026-limits-declarations)
 ("1700 values are too many" "editions" "1700" "1699" edition-2026-limits-declarations)
 ("a keyword before a type is ignored" "editions"
  "(or (type-visibility type) (feature type :default-symbol-visibility))" "(feature type :default-symbol-visibility)"
  schemas-are-judged-as-protoc-does)
 ("a nested type is exported in Edition 2024" "editions"
  "(:export-top-level (not (nested-p type)))" "(:export-top-level t)"
  schemas-are-judged-as-protoc-does)
 ("a local type is hidden from its own file" "editions"
  "(not (eq (descriptor-file type) (descriptor-file descriptor)))" "t"
  schemas-are-judged-as-protoc-does)
 ("a local message can be extended" "editions"
  "(check-visible descriptor (field-descriptor-extendee descriptor)
                    (field-descriptor-extendee-token descriptor))" "nil"
  schemas-are-judged-as-protoc-does)
 ("a method can return a local message" "editions"
  "(check-visible descriptor (method-descriptor-output descriptor)
                    (method-descriptor-output-token descriptor))" "nil"
  schemas-are-judged-as-protoc-does)
 ("a namespace may be exported" "editions"
  "(not (exported-p message))" "t"
  schemas-are-judged-as-protoc-does)
 ("a namespace may leave numbers" "editions"
  "(= (range-descriptor-end range) +max-field-number+)" "t"
  schemas-are-judged-as-protoc-does)
 ("a namespace may be nested" "editions"
  "(not (nested-p message))" "t"
  schemas-are-judged-as-protoc-does)
 ("a message in a namespace may be exported" "editions"
  "(and (enum-descriptor-p descriptor)
                          (namespace-p" "(and t
                          (namespace-p"
  schemas-are-judged-as-protoc-does)
 ("JSON keeps to the declared names" "encode-json"
  "(or (gethash keyword (enum-json-names enum))" "(or nil"
  json-has-its-own-enum-names)
 ("JSON doesn't read its own names" "decode-json"
  "(gethash value (enum-json-named enum))" "nil"
  json-has-its-own-enum-names)
 ("one name in JSON is read as the last value with it" "enums"
  "(unless (gethash string named)
             (setf" "(progn
             (setf"
  json-has-its-own-enum-names)
 ("a schema's names for JSON are dropped" "classes"
  ":json-names (value-json-names enum)" ":json-names nil"
  conformance-requests-replay)
 ("source leaves out the names for JSON" "source"
  "~@[~%  :json-names '~S~]" "~@[~*~]"
  source-defines-the-same)
 ("a name in JSON may be another value's number" "checks"
  "(/= integer number)" "nil"
  schemas-are-judged-as-protoc-does)
 ("a minus sign is ignored" "checks"
  "(if (eql sign #\\-) (- magnitude) magnitude)" "magnitude"
  schemas-are-judged-as-protoc-does)
 ("two names of a value may differ in JSON" "checks"
  "(unless (equal (and given-p custom)" "(when (eq :never (and given-p custom)"
  schemas-are-judged-as-protoc-does)
 ("two values may share a name in JSON" "checks"
  "(when (and other (/= (enum-value-descriptor-number other) number))" "(when (and nil other (/= (enum-value-descriptor-number other) number))"
  schemas-are-judged-as-protoc-does)
 ("a null character passes in a name for JSON" "checks"
  "(find (code-char 0) custom)" "nil"
  schemas-are-judged-as-protoc-does)
 ("the vector is made as long as the stream says" "streams"
  "(make-array (min wanted +first-chunk+) :element-type element-type)" "(make-array wanted :element-type element-type)"
  streams-have-limits)
 ("one octet over the limit passes" "streams"
  "(let* ((wanted (or count (1+ limit)))" "(let* ((wanted (or count limit))"
  streams-have-limits)
 ("a length over the limit is only noticed at the end" "streams"
  "(and count (> count limit))" "nil"
  streams-of-messages)
 ("what was read is lost when the vector grows" "streams"
  "(replace longer elements)" ""
  streams-hold-messages)
 ("the stream is read past the message" "streams"
  "(make-array (min wanted (* 2 end)) :element-type element-type)" "(make-array (* 2 end) :element-type element-type)"
  streams-hold-messages)
 ("a message that is cut off is decoded" "streams"
  "(and length (< end length))" "nil"
  streams-have-limits)
 ("a length that is cut off is a clean end" "streams"
  "(and (null octet) (zerop position))" "(null octet)"
  streams-of-messages)
 ("a clean end is an error" "streams"
  "((and (null octet) (zerop position)) (return nil))" ""
  streams-of-messages)
 ("a length may have 65 bits" "streams"
  "(> octet 1)" "(> octet 127)"
  streams-of-messages)
 ("the length is written after the message" "streams"
  "(write-sequence (writer-result writer) stream)
    (write-sequence octets stream)" "(write-sequence octets stream)
    (write-sequence (writer-result writer) stream)"
  streams-of-messages)
 ("text keeps the unused end of the vector" "streams"
  "(subseq characters 0 end)" "characters"
  json-and-text-on-streams)
 ("invalid UTF-8 is replaced" "text"
  ":encoding :utf-8 :errorp t))" ":encoding :utf-8 :errorp nil))"
  invalid-text random-octets-as-text)
 ("an exponent counts only for its sign" "text-reader"
  "(max -1000000 (min 1000000 (digits exponent exponent-end)))"
  "(signum (digits exponent exponent-end))"
  text-reals)
 ("a string that a Lisp has none for is never kept" "decode-text"
  "(verify-p
                 (setf" "(t
                 (setf"
  text-strings)
 ("a string that a Lisp has none for is always kept" "decode-text"
  "(verify-p
                 (setf" "(nil
                 (setf"
  text-strings)
 ("a \\u escape may have fewer digits" "json-reader"
  "(+ start 4)
                 for" "(+ start 3)
                 for"
  what-shasht-would-misread)
 ("half of a surrogate pair goes to shasht" "json-reader"
  "((not (and (< (code (+ position 2)) #xDC00)" "((not (or t (< (code (+ position 2)) #xDC00)"
  what-shasht-would-misread)
 ("any escape sequence is the second half of a pair" "json-reader"
  "(<= #xDC00 (code (+ position 8)) #xDFFF)" "(code (+ position 8))"
  what-shasht-would-misread)
 ("an escaped backslash starts an escape sequence" "json-reader"
  "((not (escape-p position)) (+ position 2))" "((not (escape-p position)) (+ position 1))"
  what-shasht-would-misread)
 ("a number may be of any length" "json-reader"
  "(> (- end position) +max-number-length+)" "nil"
  what-shasht-would-misread)
 ("an exponent may be of any length" "json-reader"
  "+max-exponent-digits+)))" "1000)))"
  what-shasht-would-misread)
 ("the zeros of an exponent count" "json-reader"
  "(find char \"+-0\")" "(find char \"+-\")"
  what-shasht-would-misread)
 ("long numbers are refused in strings" "json-reader"
  "(quoted-p (incf position))" "((and quoted-p (not (ascii-digit-p char))) (incf position))"
  what-shasht-would-misread)
 ("other scripts are refused in strings" "json-reader"
  "(setf quoted-p (not quoted-p))" "(setf quoted-p nil)"
  what-shasht-would-misread)
 ("digits of other scripts go to shasht" "json-reader"
  "((< (char-code char) 128) (incf position))" "(t (incf position))"
  what-shasht-would-misread)
 ("a surrogate goes to shasht" "json-reader"
  "(when surrogate" "(when nil"
  what-shasht-would-misread)
 ("a value may have more after it" "json-reader"
  ":single-value t" ":single-value nil"
  json-is-strict)
 ("arrays nest without a limit" "json-reader"
  ":level (reader-max-depth reader)" ":level nil"
  json-has-limits)
 ("floats are read inexactly" "json-reader"
  "'rational
                           :length" "'single-float
                           :length"
  json-numbers)
 ("the character at fault is the next one" "json-reader"
  "(if (or char (plusp left)) 1 0)" "0"
  json-is-strict)
 ("the end is taken for its last character" "json-reader"
  "(if (or char (plusp left)) 1 0)" "1"
  json-is-strict)
 ("a number in quotes may have white space" "json-reader"
  "(or (ascii-digit-p (char string 0)) (char= (char string 0) #\\-))
               (ascii-digit-p (char string (1- end)))" "t"
  json-numbers)
 ("null is an element" "decode-json"
  "(unless (eq value :unknown)
                 (vector-push-extend value values))" "(unless (eq element :null)
                 (vector-push-extend value values))"
  json-enums)
 ("an unknown field is skipped quietly" "decode-json"
  "((not (eq (reader-unknown-fields reader) :discard))" "(nil"
  json-fields)
 ("an enum's value in quotes has to be a name" "decode-json"
  "((stringp value) (number-in value))" "((stringp value) nil)"
  json-enums)
 ("an Any may have two types" "decode-json"
  "((rest types)" "(nil"
  json-any)
 ("an Any may have two values" "decode-json"
  "(or (rest members) (string/=" "(or (string/="
  json-any)
 ("some of the padding may be missing" "json-forms"
  "(and (plusp missing) (find #\\= string))" "nil"
  base-64-is-checked)
 ("base 64 has only its first set of digits" "json-forms"
  "(substitute #\\+ #\\- " "(substitute #\\+ #\\* "
  base-64-round-trips)
 ("base 64 may have white space" "json-forms"
  ":whitespace :error" ":whitespace :ignore"
  base-64-is-checked)
 ("a surrogate alone is written in JSON" "encode-json"
  "(when (find-if #'surrogate-p value)" "(when nil"
  json-refuses-wrong-values)
 ("a surrogate alone is written in the text format" "encode-text"
  "(when (find-if #'surrogate-p string)" "(when nil"
  text-refuses-wrong-values)
 ("a control character is written as it is" "encode-text"
  "(or (< code 32) (= code 127))" "(= code 127)"
  text-strings-are-escaped)
 ("an Any inside an Any loses its form" "encode-json"
  "(if (json-kind (class-of packed))" "(if nil"
  json-any)
 ("a place that isn't known is said to be one" "conditions"
  "((decode-error-position condition)
" "(t
"
  json-values-are-read)
 ("a digit too many is taken in base 64" "json-forms"
  "(cl-base64:base64-error () nil)" "(cl-base64:base64-error () (vector))"
  base-64-is-checked)
 ("a decimal is rounded down" "floats"
  "(digits (round (* magnitude" "(digits (floor (* magnitude"
  json-decimals-are-rounded-to-the-nearest)
 ("a varint of one octet is taken past the end" "reader"
  "(if (< position (reader-end reader)) (aref (reader-octets reader) position) #x80)"
  "(if (< position (length (reader-octets reader))) (aref (reader-octets reader) position) #x80)"
  within-a-message)
 ("an octet with its high bit set is a whole varint" "reader"
  "(cond ((< octet #x80)" "(cond ((<= octet #x80)"
  bad-varints)
 ("a varint of two octets is written as one" "writer"
  "(if (< value #x80) 1 (varint-size value))" "(if (<= value #x80) 1 (varint-size value))"
  varint-known-answers)
 ("required fields are checked in the outermost message only" "decoder"
  "(when (layout-required-p (class-layout class))
    (setf (decoder-required-p decoder) t))" "(when (and (layout-required-p (class-layout class)) (null (reader-path (decoder-reader decoder))))
    (setf (decoder-required-p decoder) t))"
  required-fields)
 ("no message has required fields" "metaclass"
  ":required-p (find :required fields :key #'field-label)" ":required-p nil"
  required-fields)
 ("initial values of slots are forgotten" "metaclass"
  "(and (c2mop:slot-definition-initfunction slot)" "(and nil (c2mop:slot-definition-initfunction slot)"
  initforms-are-kept)
 ("initializing a message again loses its unknown fields" "metaclass"
  "(unless (slot-boundp message 'unknown-octets)" "(progn"
  messages-are-initialized-again)
 ("initializing a message again loses its extensions" "metaclass"
  "(unless (slot-boundp message 'extensions)" "(progn"
  messages-are-initialized-again)
 ("a message keeps what its field had for a wire type" "metaclass"
  "(setf (cached-layout class) nil)" "(unless (cached-layout class) (setf (cached-layout class) nil))"
  messages-of-a-redefined-class)
 ("the growing buffer of unknown fields stays in the message" "decoder"
  "(when (and buffer (not (typep buffer 'octets)))" "(when nil"
  unknown-fields-merge))
