;;;; t/schemas.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; The schema compiler on its own: tokens, comments, imports, limits, line ends
;;; and input that is no schema at all.

(defsuite schemas :parent all
  :documentation "Reading .proto files.")

(defun utf-8 (text)
  "TEXT as octets."
  (written #'protocol-beta::write-utf-8 text))

(defun lines (&rest lines)
  "LINES as the octets of a file."
  (utf-8 (format nil "~{~A~%~}" lines)))

(defun compiled (name &rest files)
  "The file called NAME, compiled.  FILES are lists of a name and lines."
  (gethash name (protocol-beta::schema-files
                 (protocol-beta::compile-schema
                  (list name) :sources (loop for (name . lines) in files
                                             collect (list name (apply #'lines lines)))))))

(defun compile-problem (name &rest files)
  "The message of the SCHEMA-ERROR that COMPILED signals, or NIL."
  (handler-case (progn (apply #'compiled name files) nil)
    (protocol-beta:schema-error (condition) (princ-to-string condition))))

(defun first-message (file)
  "The first message of FILE."
  (first (protocol-beta::file-descriptor-messages file)))

;;; Tokens

(defun token-values (text)
  "The type and value of each token of TEXT but the last."
  (map 'list (lambda (token)
               (let ((value (protocol-beta::token-value token)))
                 (list (protocol-beta::token-type token)
                       (if (typep value '(simple-array (unsigned-byte 8) (*)))
                           (coerce value 'list)
                           value))))
       (butlast (coerce (protocol-beta::tokenize (utf-8 text)) 'list))))

(deftest tokens-have-their-values
    (:suite schemas :claim "Words, symbols, numbers and strings are read as the .proto language says")
  (expect-equal '((:identifier "a_1") (:symbol #\.) (:identifier "_B")) (token-values "a_1._B"))
  (expect-equal '((:integer 10) (:integer 8) (:integer 255) (:integer 0)) (token-values "10 010 0xFf 0"))
  (expect-equal '((:float 3/2) (:float 1/2) (:float 1000) (:float 1/100) (:float 2) (:float 5))
                (token-values "1.5 .5 1e3 1E-2 2.f 5F"))
  (expect-equal '((:float :infinity) (:float 0) (:float 0) (:float 1))
                (token-values "1e999999999999 1e-999999999999 0e999999999999 1e0000000000"))
  (expect-equal '((:string (97 34)) (:string (39)) (:string ())) (token-values "'a\"' \"'\" ''"))
  (expect-equal '((:string (7 8 9 10 11 12 13 92 39 34 63 65 65 10 255)))
                (token-values "'\\a\\b\\t\\n\\v\\f\\r\\\\\\'\\\"\\?\\x41\\101\\12\\xFF'"))
  (expect-equal '((:string (#xC3 #xA9 #xEF #xBF #xBF))) (token-values "'\\u00e9\\U0000FFFF'"))
  (dolist (text '("'\\U0001F601'" "'\\uD83D\\uDE01'"))
    (if (> char-code-limit #x10000)
        (expect-equal '((:string (#xF0 #x9F #x98 #x81))) (token-values text))
        (expect-signals protocol-beta:schema-error (token-values text))))
  (expect-equal '((:identifier "a"))
                (map 'list (lambda (token) (list (protocol-beta::token-type token)
                                                 (protocol-beta::token-value token)))
                     (subseq (protocol-beta::tokenize (octets #xEF #xBB #xBF 97)) 0 1))))

(deftest bad-tokens-are-refused
    (:suite schemas :claim "A string with half a surrogate pair, an octet beyond ASCII and a number of 1001 digits are refused")
  (dolist (text (list "'\\uD83D'" "'\\uD83Dx'" "'\\uD83D\\u0041'" "'\\uDE01'"
                      (string (code-char 233)) (string (code-char 1))
                      (make-string 1001 :initial-element #\1)
                      (concatenate 'string "0" (make-string 1001 :initial-element #\1))
                      (concatenate 'string "0x" (make-string 1001 :initial-element #\1))))
    (expect-signals protocol-beta:schema-error (token-values text) :description text))
  (expect-equal 1 (length (token-values (make-string 1000 :initial-element #\1)))))

(deftest positions-count-octets
    (:suite schemas :claim "A token's line and column count from 1, in octets")
  (let ((tokens (protocol-beta::tokenize (utf-8 (format nil "a~%  '~A' b" (code-char 233))))))
    (expect-equal '((1 1) (2 3) (2 8) (2 9))
                  (map 'list (lambda (token) (list (protocol-beta::token-line token)
                                                   (protocol-beta::token-column token)))
                       tokens))))

;;; Comments

(defun comments (&rest lines)
  "The comment of each field of the first message in LINES."
  (mapcar #'protocol-beta::descriptor-comment
          (protocol-beta::message-descriptor-fields
           (first-message (compiled "t.proto" (cons "t.proto" lines))))))

(defun text-lines (&rest lines)
  "LINES as the text of a comment."
  (format nil "~{~A~%~}" lines))

;;; protoc 37.1 gives these comments for the same schema.
(deftest comments-find-their-declaration
    (:suite schemas :claim "A comment belongs to the declaration that descriptor.proto's SourceCodeInfo gives it to")
  (expect-equal
   (list (text-lines " Above a," " in two lines.")
         (text-lines " After b.")
         nil
         (text-lines " Just above d.")
         (format nil " Block above e,~% second line.~%third. ")
         (text-lines " On the next line, with an empty one below.")
         nil
         " one "
         " On the same line."
         (format nil "*~% doc~%"))
   (comments "syntax = 'proto3'; message A {"
             "  // Above a,"
             "  // in two lines."
             "  int32 a = 1;  // After a, which isn't used."
             "  int32 b = 2;  // After b."
             "  int32 c = 3;"
             ""
             "  // Detached."
             ""
             "  // Just above d."
             "  int32 d = 4;"
             "  /* Block above e,"
             "   * second line."
             "     third. */"
             "  int32 e = 5;"
             "  int32 f = 6;"
             "  // On the next line, with an empty one below."
             ""
             "  int32 g = 7;"
             "  /* one */ int32 h = 8; /* two */"
             "  int32 j = 10; /* On the same line.*/"
             "  // On the next one."
             ""
             "  /**"
             "   * doc"
             "   */"
             "  int32 i = 9;"
             "}")))

(deftest comments-document-every-kind
    (:suite schemas :claim "Messages, oneofs, enums, their values, services and methods take their comments")
  (let ((file (compiled "t.proto" '("t.proto"
                                    "// 1" "message A {" "// 2" "oneof o { int32 a = 1; }" "}"
                                    "// 3" "enum E {" "X = 0; // 4" "}"
                                    "// 5" "service S {" "// 6" "rpc M (A) returns (A);" "}"))))
    (expect-equal (mapcar (lambda (digit) (format nil " ~D~%" digit)) '(1 2 3 4 5 6))
                  (mapcar #'protocol-beta::descriptor-comment
                          (list (first-message file)
                                (first (protocol-beta::message-descriptor-oneofs (first-message file)))
                                (first (protocol-beta::file-descriptor-enums file))
                                (first (protocol-beta::enum-descriptor-enum-values
                                        (first (protocol-beta::file-descriptor-enums file))))
                                (first (protocol-beta::file-descriptor-services file))
                                (first (protocol-beta::service-descriptor-methods
                                        (first (protocol-beta::file-descriptor-services file)))))))))

(deftest odd-comments-are-text
    (:suite schemas :claim "A comment that isn't UTF-8 is still a string, one octet to a character")
  (let ((octets (concatenate '(simple-array (unsigned-byte 8) (*))
                             (utf-8 "//") (octets 233 10) (utf-8 "message A { }"))))
    (expect-equal (format nil "~A~%" (code-char 233))
                  (protocol-beta::token-comment (aref (protocol-beta::tokenize octets) 0)))))

;;; Line ends

(defun with-carriage-returns (octets)
  "OCTETS with a carriage return before each line feed."
  (coerce (loop for octet across octets
                when (= octet 10) collect 13
                collect octet)
          '(simple-array (unsigned-byte 8) (*))))

(deftest line-ends-do-not-matter
    (:suite schemas :claim "A schema with CR LF line ends gives the same tokens, comments and positions as with LF")
  (dolist (name '("any" "descriptor" "struct" "java_features"))
    (let ((octets (protocol-beta::bundled-source (format nil "google/protobuf/~A.proto" name))))
      (expect (equalp (protocol-beta::tokenize octets)
                      (protocol-beta::tokenize (with-carriage-returns octets))))))
  (dolist (case (schema-cases))
    (when (rest case)
      (expect-equal (princ-to-string (schema-problem (case-octets case)))
                    (princ-to-string (schema-problem (with-carriage-returns (case-octets case))))))))

;;; Imports

(deftest imports-make-names-visible
    (:suite schemas :claim "A file sees what it imports and what that imports publicly, and nothing else")
  (let ((a '("a.proto" "package p; message A { }"))
        (public '("b.proto" "package q; import public 'a.proto';"))
        (private '("b.proto" "package q; import 'a.proto';"))
        (user '("c.proto" "package p; import 'b.proto'; message C { optional A a = 1; }")))
    (expect-equal nil (compile-problem "c.proto" a public user))
    (expect-equal "c.proto:1:51: \"A\" is not defined.  It is defined in \"a.proto\", which this file doesn't import."
                  (compile-problem "c.proto" a private user))))

(deftest public-imports-meet
    (:suite schemas :claim "Two public imports of the same file make its names visible once")
  (expect-equal nil (compile-problem "d.proto" '("a.proto" "message A { }")
                                     '("b.proto" "import public 'a.proto';")
                                     '("c.proto" "import public 'a.proto'; import public 'b.proto';")
                                     '("d.proto" "import 'c.proto'; message D { optional A a = 1; }"))))

(deftest proto3-extends-only-options
    (:suite schemas :claim "A proto3 file can't extend another file's message")
  (expect-equal "b.proto:1:65: proto3 has no extensions, except of the options."
                (compile-problem "b.proto" '("a.proto" "message A { extensions 1; }")
                                 '("b.proto" "syntax = 'proto3'; import 'a.proto'; extend A { optional string b = 1; }"))))

(deftest features-of-languages-are-their-own
    (:suite schemas :claim "An extension of the features changes no feature of the library's, even one with the same name")
  (let ((file (compiled "b.proto"
                        '("a.proto"
                          "edition = '2023'; import 'google/protobuf/descriptor.proto';"
                          "message X {"
                          "  enum E { NONE = 0; CLOSED = 1; }"
                          "  E e = 1 [features.field_presence = EXPLICIT, targets = TARGET_TYPE_FILE,"
                          "           feature_support = { edition_introduced: EDITION_2023 },"
                          "           edition_defaults = { edition: EDITION_LEGACY value: 'NONE' }];"
                          "}"
                          "extend google.protobuf.FeatureSet { X enum_type = 9995; }")
                        '("b.proto"
                          "edition = '2023'; import 'a.proto';"
                          "option features.(enum_type).e = CLOSED;"))))
    (expect-equal :open (protocol-beta::feature file :enum-type))))

(deftest schemas-print-briefly
    (:suite schemas :claim "Schemas and descriptors print as a line that names them, not what they are linked to")
  (let* ((schema (protocol-beta::compile-schema '("t.proto")
                                                :sources (list (list "t.proto" (lines "package p; message A { }")))))
         (file (gethash "t.proto" (protocol-beta::schema-files schema))))
    (expect (search "1 file" (princ-to-string schema)))
    (expect (search "t.proto" (princ-to-string file)))
    (expect (search "p.A" (princ-to-string (first-message file))))))

(deftest edition-2026-limits-declarations
    (:suite schemas :claim "A message or enum of Edition 2026 may declare as much as it allows and no more, and with the feature off as much as it likes")
  (labels ((numbered (count control)
             (format nil (concatenate 'string "~{" control "~}") (loop for number from 1 to count collect number)))
           (problem (text &optional (edition "2026"))
             (let ((problem (schema-problem (utf-8 (format nil "edition = '~A'; ~A" edition text)))))
               (and problem (protocol-beta:schema-error-reason problem))))
           (check (what limit text)
             (expect-equal nil (problem (funcall text limit)) :description what)
             (expect (search (format nil "more than ~D ~A." limit what) (problem (funcall text (1+ limit)))))
             (expect-equal nil (problem (funcall text (1+ limit)) "2024") :description what)
             (expect-equal nil (problem (concatenate 'string "option features.enforce_naming_style = STYLE2024; "
                                                     (let ((text (funcall text (1+ limit))))
                                                       (concatenate 'string (subseq text 0 (1+ (position #\{ text)))
                                                                    " option features.enforce_proto_limits = LEGACY_NO_EXPLICIT_LIMITS;"
                                                                    (subseq text (1+ (position #\{ text)))))))
                           :description what)))
    (check "fields" 1500 (lambda (count)
                           (format nil "message M { ~A }" (numbered count "int32 f~D = ~:*~D; "))))
    (check "oneofs" 1000 (lambda (count)
                           (format nil "message M { ~A }" (numbered count "oneof o~D { int32 f~:*~D = ~:*~D; } "))))
    (check "values" 1700 (lambda (count)
                           (format nil "enum E { E_NONE = 0; ~A }" (numbered (1- count) "E_V~D = ~:*~D; "))))
    ;; The oneof is what has the option.
    (let ((text (lambda (count)
                  (format nil "message M { int32 more = 1500; oneof one { ~A } }"
                          (numbered count "int32 f~D = ~:*~D; ")))))
      (expect-equal nil (problem (funcall text 1200)))
      (expect (search "\"one\" has more than 1200 fields." (problem (funcall text 1201)))))
    ;; What protoc makes of proto3's optional fields isn't a oneof.
    (expect-equal nil (let ((problem (schema-problem
                                      (utf-8 (format nil "syntax = 'proto3'; message M { ~A }"
                                                     (numbered 1100 "optional int32 f~D = ~:*~D; "))))))
                        (and problem (princ-to-string problem))))))

(deftest cycles-are-refused
    (:suite schemas :claim "Files that import each other are refused with the names of the cycle")
  (expect-equal "b.proto:1:8: The files import each other: a.proto -> b.proto -> a.proto."
                (compile-problem "a.proto" '("a.proto" "import 'b.proto';") '("b.proto" "import 'a.proto';")))
  (expect-equal "a.proto:1:8: The files import each other: a.proto -> a.proto."
                (compile-problem "a.proto" '("a.proto" "import 'a.proto';"))))

(deftest imports-nest-to-a-limit
    (:suite schemas :claim "One hundred files may import each other in a chain, and no more")
  (flet ((chain (length)
           (apply #'compile-problem "0.proto"
                  (loop for index below length
                        collect (list (format nil "~D.proto" index)
                                      (if (= index (1- length))
                                          ""
                                          (format nil "import '~D.proto';" (1+ index))))))))
    (expect-equal nil (chain 100))
    (expect (search "nested too deeply" (chain 101)))))

(deftest names-are-shared-by-files
    (:suite schemas :claim "Two files can't define the same name, or use one as both a package and a message")
  (expect-equal "b.proto:1:38: \"p.A\" is already defined in \"a.proto\"."
                (compile-problem "b.proto" '("a.proto" "package p; message A { }")
                                 '("b.proto" "package p; import 'a.proto'; message A { }")))
  (expect-equal "b.proto:1:28: \"p\" is already defined in \"a package\"."
                (compile-problem "b.proto" '("a.proto" "package p; message A { }")
                                 '("b.proto" "import 'a.proto';  message p { }")))
  (expect-equal "b.proto:1:27: \"p\" is defined as something other than a package in \"a.proto\"."
                (compile-problem "b.proto" '("a.proto" "message p { }")
                                 '("b.proto" "import 'a.proto'; package p;"))))

(deftest sources-come-first
    (:suite schemas :claim "A file is looked for in the sources given, then the directories, then what is bundled")
  (flet ((messages (&rest arguments)
           (length (protocol-beta::file-descriptor-messages
                    (gethash "google/protobuf/any.proto"
                             (protocol-beta::schema-files
                              (apply #'protocol-beta::compile-schema '("google/protobuf/any.proto")
                                     arguments)))))))
    (expect-equal 1 (messages))
    (expect-equal 1 (messages :directories (list (data-file "nowhere/"))))
    (expect-equal 2 (messages :directories (list (data-file "nowhere/") (data-file "own/"))))
    (expect-equal 0 (messages :directories (list (data-file "own/"))
                              :sources (list (list "google/protobuf/any.proto" (octets)))))))

(deftest missing-files-are-named
    (:suite schemas :claim "The error for a file that isn't there, or whose name could leave the directories, gives its name")
  (expect-equal "x.proto:The file \"x.proto\" wasn't found." (compile-problem "x.proto"))
  ;; Neither a directory nor a file without a name.
  (dolist (name '("google/protobuf" "google/protobuf/.proto"))
    (expect-equal (format nil "~A:The file \"~:*~A\" wasn't found." name)
                  (handler-case (protocol-beta::compile-schema
                                 (list name) :directories (list (data-file "own/")))
                    (protocol-beta:schema-error (condition) (princ-to-string condition)))))
  (dolist (name (list "" "/x.proto" "a//x.proto" "./x.proto" "../x.proto" "a/../x.proto" "a\\x.proto"
                  "c:x.proto" "a/" "a:x" (string (code-char 0))))
    (expect-equal (format nil "~A:\"~:*~A\" isn't a relative path with \"/\" between its parts." name)
                  (compile-problem name))))

;;; What fields end up with

(defun field-reports (key &rest lines)
  "What KEY gives for each field of the last message in LINES."
  (mapcar key (protocol-beta::message-descriptor-fields
               (first (last (protocol-beta::file-descriptor-messages
                             (compiled "t.proto" (cons "t.proto" lines))))))))

(deftest names-resolve-innermost-first
    (:suite schemas :claim "A name means the nearest thing it can, going outwards from the message it is written in")
  (expect-equal '("C.A" "A" "B")
                (field-reports (lambda (field)
                                 (protocol-beta::descriptor-full-name
                                  (protocol-beta::field-descriptor-reference field)))
                               "message A { } message B { }"
                               "message C { message A { } optional A a = 1; optional .A b = 2; optional B c = 3; }"))
  (expect-equal '("p.C.A" "p.A" "p.B" "p.A")
                (field-reports (lambda (field)
                                 (protocol-beta::descriptor-full-name
                                  (protocol-beta::field-descriptor-reference field)))
                               "package p; message A { } message B { }"
                               "message C { message A { } optional A a = 1; optional p.A b = 2;"
                               "  optional B c = 3; optional .p.A d = 4; }")))

(deftest defaults-have-their-values
    (:suite schemas :claim "Defaults are rounded to the field's type and keep their sign, infinities and NaN")
  (expect-equal '(:-infinity :infinity :-infinity :nan 3/2 -5 "a" (0 255))
                (field-reports (lambda (field)
                                 (let ((value (protocol-beta::field-descriptor-default field)))
                                   (cond ((typep value 'float)
                                          (let ((class (protocol-beta:classify-float value)))
                                            (if (eq class :finite) (rational value) class)))
                                         ((typep value '(simple-array (unsigned-byte 8) (*)))
                                          (coerce value 'list))
                                         (t value))))
                               "message M { optional double a = 1 [default = -1e999];"
                               "optional float b = 2 [default = 1e39]; optional float c = 3 [default = -inf];"
                               "optional double d = 4 [default = nan]; optional float e = 5 [default = 1.5];"
                               "optional int64 f = 6 [default = -5]; optional string g = 7 [default = 'a'];"
                               "optional bytes h = 8 [default = '\\0\\xff']; }")))

(deftest members-of-oneofs-have-features
    (:suite schemas :claim "A member of a oneof takes the features of its file as other fields do")
  (expect-equal '(:group :group)
                (field-reports #'protocol-beta::field-descriptor-type
                               "edition = '2023'; option features.message_encoding = DELIMITED;"
                               "message M { M a = 1; oneof b { M c = 2; } }")))

(deftest presence-follows-features
    (:suite schemas :claim "A field's presence and packing follow its syntax and features")
  (flet ((report (&rest lines)
           (apply #'field-reports (lambda (field)
                                    (list (protocol-beta::presence field)
                                          (protocol-beta::field-descriptor-packed-p field)))
                  lines)))
    (expect-equal '((:required nil) (:explicit nil) (nil nil) (nil t))
                  (report "message M { required int32 a = 1; optional int32 b = 2;"
                          "repeated int32 c = 3; repeated int32 d = 4 [packed = true]; }"))
    (expect-equal '((:implicit nil) (:explicit nil) (nil t) (nil nil) (nil nil) (:explicit nil) (:explicit nil))
                  (report "syntax = 'proto3'; message M { int32 a = 1; optional int32 b = 2;"
                          "repeated int32 c = 3; repeated int32 d = 4 [packed = false]; repeated string e = 5;"
                          "M f = 6; oneof g { int32 h = 7; } }"))
    (expect-equal '((:explicit nil) (:implicit nil) (:required nil) (nil t) (nil nil))
                  (report "edition = '2023'; message M { int32 a = 1;"
                          "int32 b = 2 [features.field_presence = IMPLICIT];"
                          "int32 c = 3 [features.field_presence = LEGACY_REQUIRED]; repeated int32 d = 4;"
                          "repeated int32 e = 5 [features.repeated_field_encoding = EXPANDED]; }"))))

;;; Limits

(deftest schemas-have-limits
    (:suite schemas :claim "A file, a name, a package, messages and option values can't grow past their limits")
  (flet ((problem (control &rest arguments)
           (compile-problem "t.proto" (list "t.proto" (apply #'format nil control arguments))))
         (many (count text)
           (with-output-to-string (out)
             (loop repeat count do (write-string text out)))))
    (expect-equal nil (problem "~A~A" (many 31 "message A { ") (many 31 "}")))
    (expect (search "nested too deeply" (problem "~A~A" (many 32 "message A { ") (many 32 "}"))))
    (expect-equal nil (problem "package a~A;" (many 99 ".a")))
    (expect (search "too long" (problem "package a~A;" (many 100 ".a"))))
    (expect-equal nil (problem "message ~A { }" (many 1000 "a")))
    (expect (search "too long" (problem "message ~A { }" (many 1001 "a"))))
    (expect (search "too long" (problem "package ~A;" (many 1001 "a"))))
    (let ((control "import 'google/protobuf/descriptor.proto'; message M { optional M m = 1; } extend google.protobuf.FileOptions { optional M x = 50000; } option (x) = ~A{ }~A;"))
      (expect-equal nil (problem control (many 99 "{ m ") (many 99 "}")))
      (expect (search "nested too deeply" (problem control (many 100 "{ m ") (many 100 "}"))))))
  (flet ((sized (size limit)
           (handler-case (progn (protocol-beta::compile-schema
                                 '("t.proto") :max-size limit
                                 :sources (list (list "t.proto" (utf-8 (make-string size :initial-element #\Space)))))
                                nil)
             (protocol-beta:schema-error (condition) (protocol-beta:schema-error-reason condition)))))
    (expect-equal nil (sized 100 100))
    (expect-equal "The file is larger than the limit of 100 octets." (sized 101 100)))
  (expect-signals protocol-beta:schema-error
      (protocol-beta::read-file-octets (data-file "own/google/protobuf/any.proto") 10))
  (expect-equal "The file is larger than the limit of 10 octets."
                (handler-case (protocol-beta::compile-schema
                               '("google/protobuf/any.proto") :max-size 10
                               :directories (list (data-file "own/")))
                  (protocol-beta:schema-error (condition)
                    (protocol-beta:schema-error-reason condition)))))

;;; Anything at all

(defun pieces (octets)
  "OCTETS cut where each token starts, as a vector."
  (let* ((lines (coerce (cons 0 (loop for octet across octets
                                      for index from 1
                                      when (= octet 10) collect index))
                        'vector))
         (starts (map 'list (lambda (token)
                              (+ (aref lines (1- (protocol-beta::token-line token)))
                                 (protocol-beta::token-column token) -1))
                      (protocol-beta::tokenize octets))))
    (coerce (loop for (start end) on (cons 0 (remove 0 starts))
                  while end
                  collect (subseq octets start end))
            'vector)))

(defun changed (pieces random)
  "The octets of PIECES with one to three of them deleted, doubled, swapped or
replaced.  RANDOM is a function that gives a random integer below its argument."
  (let ((pieces (copy-seq pieces)))
    (flet ((any () (funcall random (length pieces))))
      (loop repeat (1+ (funcall random 3))
            do (let ((index (any)))
                 (ecase (funcall random 4)
                   (0 (setf (aref pieces index) (octets)))
                   (1 (setf (aref pieces index)
                            (concatenate 'vector (aref pieces index) (aref pieces index))))
                   (2 (rotatef (aref pieces index) (aref pieces (any))))
                   (3 (setf (aref pieces index) (aref pieces (any))))))))
    (let ((octets (make-array (reduce #'+ pieces :key #'length) :element-type '(unsigned-byte 8)))
          (start 0))
      (loop for piece across pieces
            do (replace octets piece :start1 start)
               (incf start (length piece)))
      octets)))

(defun valid-sources ()
  "The PIECES of each valid schema in t/data/schema-cases.sexp, as a vector."
  (coerce (loop for case in (schema-cases)
                unless (rest case)
                  collect (pieces (case-octets case)))
          'vector))

(defun changed-schemas ()
  "A generator of valid schemas with a few tokens changed."
  (let ((sources (valid-sources)))
    (make-generator (lambda (prng)
                      (flet ((random-below (limit) (prng-below prng limit)))
                        (changed (aref sources (random-below (length sources))) #'random-below)))
                    "schemas with changed tokens")))

(deftest changed-schemas-only-signal-schema-error
    (:suite schemas :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "A schema with a few tokens changed is compiled or refused with SCHEMA-ERROR, and nothing else happens")
  (with-factors ((octets (changed-schemas)))
    (let ((problem (schema-problem octets)))
      (expect (or (null problem) (stringp (princ-to-string problem)))))))

(deftest random-octets-only-signal-schema-error
    (:suite schemas :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "Random octets are refused with SCHEMA-ERROR, and nothing else happens")
  (with-factors ((octets (octet-vectors 200)))
    (let ((problem (schema-problem octets)))
      (expect (or (null problem) (stringp (princ-to-string problem)))))))

(deftest known-differences-are-accepted
    (:suite schemas :claim "The schemas that docs/schemas.md says only protoc refuses are accepted")
  (dolist (lines (schema-differences))
    (expect-equal nil (let ((problem (schema-problem (case-octets (list lines)))))
                        (and problem (princ-to-string problem)))
                  :description (first lines))))
