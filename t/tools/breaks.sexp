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
  signed-integers-round-trip)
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
  unbound-ordinary-slots))
