;;;; t/source.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta-test)

;;; Schemas as Lisp source, and as components of ASDF systems.

(defsuite source :parent all
  :documentation "SCHEMA-SOURCE and PROTOCOL-BETA/ASDF.")

(defun call-with-directory (function)
  "Call FUNCTION with a new directory for temporary files, and delete it and what
ASDF compiled from it afterwards."
  (let ((directory (uiop:ensure-directory-pathname
                    (uiop:subpathname (uiop:temporary-directory)
                                      (format nil "protocol-beta-test-~36R"
                                              (random (expt 36 10) (make-random-state t)))))))
    (ensure-directories-exist directory)
    (unwind-protect (funcall function (truename directory))
      (dolist (path (list directory (asdf:apply-output-translations (truename directory))))
        (uiop:delete-directory-tree path :validate (lambda (path)
                                                     (search "protocol-beta-test-" (namestring path)))
                                         :if-does-not-exist :ignore)))))

(defun load-system-anew (name)
  "Load the system NAME as if ASDF weren't running this test already.  What it saw of
the files so far would count for the rest of the run otherwise."
  (let ((cache (or (uiop:find-symbol* '#:*asdf-session* '#:asdf/session nil)
                   (uiop:find-symbol* '#:*asdf-cache* '#:asdf/cache))))
    (progv (list cache) '(nil)
      (asdf:load-system name))))

(defun write-file (path text)
  "Make TEXT, in UTF-8, the contents of the file PATH."
  (ensure-directories-exist path)
  (with-open-file (stream path :direction :output :if-exists :supersede
                               :element-type '(unsigned-byte 8))
    (write-sequence (utf-8 text) stream)))

(defun load-source (source)
  "Compile and load SOURCE, the text of a Lisp file."
  (call-with-directory
   (lambda (directory)
     (let ((path (uiop:subpathname directory "source.lisp")))
       (write-file path source)
       (handler-bind ((warning #'muffle-warning))
         (load (compile-file path :external-format uiop:*utf-8-external-format*)))))))

(defun type-text (type)
  "TYPE, the type of a field, as text without the names of packages."
  (if (symbolp type) (symbol-name type) (format nil "~(~{~A~^ ~}~)" (mapcar #'type-text type))))

(defun field-facts (field)
  "Everything about FIELD that the codec uses."
  (list (symbol-name (protocol-beta::field-name field))
        (protocol-beta::field-number field)
        (type-text (protocol-beta::field-type field))
        (protocol-beta::field-key-type field)
        (protocol-beta::field-label field)
        (and (protocol-beta::field-oneof field)
             (symbol-name (protocol-beta::field-oneof field)))
        (let ((default (protocol-beta::field-default field)))
          ;; NaN isn't equal to itself.
          (if (floatp default)
              (list (type-of default) (protocol-beta::double-bits default))
              default))
        (protocol-beta::field-default-p field)
        (protocol-beta::field-implicit-p field)
        (protocol-beta::field-packed-p field)
        (protocol-beta::field-delimited-p field)
        (protocol-beta::field-verify-p field)
        (protocol-beta::field-schema-name field)
        (protocol-beta::field-json-name field)
        (protocol-beta::field-extension-p field)
        (let ((value-field (protocol-beta::field-value-field field)))
          (and value-field (field-facts value-field)))))

(defun enum-facts (enum)
  "The names that the schema of ENUM gives it and its values."
  (flet ((sorted-entries (table)
           (sort (loop for key being the hash-keys of table using (hash-value value)
                       collect (list key value))
                 #'string< :key #'first)))
    (cons (protocol-beta::enum-schema-name enum)
          (mapcar #'sorted-entries
                  (list (protocol-beta::enum-names enum) (protocol-beta::enum-named enum)
                        (protocol-beta::enum-json-names enum) (protocol-beta::enum-json-named enum))))))

(defun type-facts (name)
  "Everything about the class or enum called NAME that its schema says."
  (let ((class (find-class name nil)))
    (if (typep class 'protocol-beta:message-class)
        (list (documentation class t)
              (protocol-beta:message-type-name class)
              (protocol-beta::message-set-class-p class)
              (loop for field across (protocol-beta::layout-fields (protocol-beta::class-layout class))
                    collect (field-facts field))
              (loop for slot in (c2mop:class-direct-slots class)
                    collect (let ((text (documentation slot t)))
                              ;; DEFCLASS on Clasp makes a list of it.
                              (when (consp text)
                                (setf text (first text)))
                              (if (equal text "") nil text))))
        (list (documentation name 'type)
              (protocol-beta:enum-values name)
              (enum-facts (protocol-beta::find-enum name))
              (typep 12345 name)))))

(deftest long-source-is-written
    (:suite source :claim "An enum may have more values than a stack has room for")
  (let ((text (with-output-to-string (text)
                (format text "syntax = 'proto3'; package pb_test.long; enum Long {")
                (loop for number below 10000
                      do (format text " V~D = ~:*~D;" number))
                (write-string " }" text))))
    (expect (search "(:v9999 9999)" (protocol-beta:schema-source
                                     "t.proto" :sources (list (list "t.proto" text)))))))

(defun renamed (packages)
  "The :PACKAGES that give each of PACKAGES, names of a schema's packages, another
Lisp package than LOAD-SCHEMA would."
  (loop for package in packages
        collect (list package (concatenate 'string "SOURCE." (protocol-beta::lisp-name package)))))

(defun counterpart (name)
  "The symbol that NAME, one that LOAD-SCHEMA made, is in the package of RENAMED."
  (find-name (symbol-name name)
             (concatenate 'string "SOURCE." (package-name (symbol-package name)))))

(deftest source-is-readable
    (:suite source :claim "The source of a schema is the forms a person would write, with its comments as documentation")
  (expect-equal
   (text-lines ";;;; Made by PROTOCOL-BETA from the Protocol Buffers schema"
          ";;;; test.proto"
          ";;;; Change that instead of this file."
          ""
          "(in-package #:cl-user)"
          ""
          "(eval-when (:compile-toplevel :load-toplevel :execute)"
          "  (protocol-beta:ensure-schema-package '#:pb-test.source"
          "    '(#:line.wrapping"
          "      #:line"
          "      #:item"
          "      #:how-many"
          "      #:key"
          "      #:sizes"
          "      #:wrapping"
          "      #:mark"
          "      #:note)))"
          ""
          "(protocol-beta:ensure-enum 'pb-test.source:line.wrapping"
          "  '((:none 0)"
          "    (:gift-box 1))"
          "  :closed t"
          "  :schema-name \"pb_test.source.Line.Wrapping\""
          "  :names '((\"GiftBox\" :gift-box))"
          "  :documentation \"How it is \\\"wrapped\\\".\")"
          ""
          "(defclass pb-test.source:line (protocol-beta:message)"
          "  ((pb-test.source:item :accessor pb-test.source:item :initarg :item"
          "    :number 1 :field-type :string :label :required :verify-utf-8 nil"
          "    :documentation \"What it is.\")"
          "   (pb-test.source:how-many :accessor pb-test.source:how-many :initarg :how-many"
          "    :number 2 :field-type :double :default 1.5d0 :oneof pb-test.source:key :schema-name \"howMany\")"
          "   (pb-test.source:sizes :accessor pb-test.source:sizes :initarg :sizes"
          "    :number 3 :field-type (:map :int32 pb-test.source:line))"
          "   (pb-test.source:wrapping :accessor pb-test.source:wrapping :initarg :wrapping"
          "    :number 4 :field-type pb-test.source:line.wrapping :default :gift-box)"
          "   (pb-test.source:mark :accessor pb-test.source:mark :initarg :mark"
          "    :number 6 :field-type :string :default \"\\\"\\\\\" :verify-utf-8 nil :json-name \"@mark\"))"
          "  (:metaclass protocol-beta:message-class)"
          "  (:schema-name \"pb_test.source.Line\")"
          "  (:documentation \"A line of an order.\"))"
          ""
          "(protocol-beta:ensure-extension 'pb-test.source:note 'pb-test.source:line"
          "  :number 5 :field-type :bytes :default #(97 0) :schema-name \"pb_test.source.note\")")
   (values (protocol-beta:schema-source "test.proto" :sources (list (list "test.proto" "
package pb_test.source;
// A line of an order.
message Line {
  // What it is.
  required string item = 1;
  oneof key { double howMany = 2 [default = 1.5]; }
  map<int32, Line> sizes = 3;
  // How it is \"wrapped\".
  enum Wrapping { NONE = 0; GiftBox = 1; }
  optional Wrapping wrapping = 4 [default = GiftBox];
  optional string mark = 6 [default = '\"\\\\', json_name = '@mark'];
  extensions 5;
}
extend Line { optional bytes note = 5 [default = 'a\\0']; }
"))))))

(deftest source-defines-the-same
    (:suite source :claim "Compiled source defines the classes, enums and extensions that LOAD-SCHEMA does")
  (loop for (file . packages) in '(("google/protobuf/test_messages_proto2.proto"
                                    "protobuf_test_messages.proto2")
                                   ("google/protobuf/unittest.proto"
                                    "proto2_unittest" "proto2_unittest_import")
                                   ("conformance/test_protos/test_messages_edition2023.proto"
                                    "protobuf_test_messages.editions")
                                   ("conformance/test_protos/test_messages_edition2026.proto"
                                    "protobuf_test_messages.editions"))
        for arguments = (list file :directories (list (data-file "google/")))
        for names = (apply #'protocol-beta:load-schema arguments)
        do (load-source (apply #'protocol-beta:schema-source
                               (append arguments (list :packages (renamed packages)))))
           (dolist (name names)
             (expect-equal (type-facts name) (type-facts (counterpart name))
                           :test #'equalp :description (symbol-name name)))))

(deftest source-encodes-the-same
    (:suite source :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "A class from source decodes and encodes what the one from LOAD-SCHEMA does")
  (with-factors ((seed (unsigned 60)))
    (let* ((name (first (all-types)))
           (octets (protocol-beta:encode-message
                    (random-message (make-prng seed) (find-class name) 3))))
      (expect (equalp octets (protocol-beta:encode-message
                              (protocol-beta:decode-message (counterpart name) octets)))))))

(deftest source-makes-packages-with-care
    (:suite source :claim "ENSURE-SCHEMA-PACKAGE makes a package once, leaves a stranger's alone, and takes one that was chosen")
  (let ((package (protocol-beta:ensure-schema-package '#:pb-test.made '(#:one))))
    (expect (eq package (protocol-beta:ensure-schema-package "PB-TEST.MADE" '("TWO" #:one))))
    (find-name "ONE" package)
    (find-name "TWO" package))
  (make-package "PB-TEST.STRANGE" :use '(#:common-lisp))
  (expect-equal "There is a Lisp package called PB-TEST.STRANGE already."
                (handler-case (protocol-beta:ensure-schema-package '#:pb-test.strange '(#:a))
                  (protocol-beta:schema-error (condition) (princ-to-string condition))))
  (expect-equal nil (find-symbol "A" "PB-TEST.STRANGE"))
  (protocol-beta:ensure-schema-package '#:pb-test.strange '(#:a #:list) :chosen t)
  (find-name "A" "PB-TEST.STRANGE")
  (expect-equal '(list :inherited) (multiple-value-list (find-symbol "LIST" "PB-TEST.STRANGE"))))

(deftest source-can-leave-out-imports
    (:suite source :claim "What is defined elsewhere is left out, with what only it imports, and the names of the files are returned")
  (flet ((source (&rest without)
           (multiple-value-list
            (protocol-beta:schema-source
             "a.proto" :without without
                       :sources '(("a.proto" "package pb_test.wa; import 'b.proto'; message A { optional pb_test.wb.B b = 1; }")
                                  ("b.proto" "package pb_test.wb; import 'c.proto'; message B { optional pb_test.wc.C c = 1; }")
                                  ("c.proto" "package pb_test.wc; message C { }"))))))
    (expect-equal '(("c.proto" "b.proto" "a.proto") ("a.proto" "b.proto" "c.proto")) (rest (source)))
    (destructuring-bind (text defined read) (source "b.proto")
      (expect-equal '(("a.proto") ("a.proto" "b.proto" "c.proto")) (list defined read))
      (expect (search "(defclass pb-test.wa:a " text))
      (expect (search "'#:pb-test.wb" text))
      (expect (not (search "(defclass pb-test.wb:b " text)))
      (expect (not (search "pb-test.wc" text)))))
  (expect-equal '("a.proto" "b.proto" "d.proto" "c.proto")
                (third (multiple-value-list
                        (protocol-beta:schema-source
                         "a.proto" :sources '(("a.proto" "package pb_test.xa; import 'b.proto'; import 'c.proto';")
                                              ("b.proto" "package pb_test.xb; import 'd.proto';")
                                              ("c.proto" "package pb_test.xc; import 'd.proto';")
                                              ("d.proto" "package pb_test.xd;")))))
                :description "a file that two others import"))

;;; Systems

(defparameter *system-files*
  '(("protocol-beta-test-shop.asd" "
(defsystem \"protocol-beta-test-shop\"
  :defsystem-depends-on (\"protocol-beta/asdf\")
  :depends-on (\"protocol-beta\")
  :components ((:file \"packages\")
               (:module \"proto\"
                :depends-on (\"packages\")
                :components ((\"protocol-beta/asdf:schema-file\" \"acme/money\"
                              :directories (\"proto/\" \"more/\"))
                             (\"protocol-beta/asdf:schema-file\" \"shop\"
                              :depends-on (\"acme/money\")
                              :directories (\"proto/\" \"more/\")
                              :packages ((\"pb_test.shop\" #:pb-test-shop)))))
               (:module \"api\"
                :depends-on (\"proto\")
                :components ((\"protocol-beta/asdf:schema-file\" \"api\"
                              :directories (\"api/\" \"proto/\" \"more/\")
                              :packages ((\"pb_test.shop\" #:pb-test-shop)))))
               (:file \"shop\" :pathname \"proto/shop\" :depends-on (\"proto\"))))
")
    ("api/api.proto" "
syntax = 'proto3';
package pb_test.api;
import 'shop.proto';
message Order { repeated shop.Line lines = 1; }
")
    ("packages.lisp" "(defpackage #:pb-test-shop (:use #:cl) (:export #:price))")
    ("proto/acme/money.proto" "
syntax = 'proto3';
package pb_test.acme;
import 'unit.proto';
import 'google/protobuf/timestamp.proto';
// Größe
message Money { int64 units = 1; google.protobuf.Timestamp at = 2; Unit unit = 4; }
")
    ("more/unit.proto" "syntax = 'proto3'; package pb_test.acme; message Unit { int32 size = 1; }")
    ("more/size.proto" "syntax = 'proto3'; package pb_test.size; message Size { int32 height = 1; }")
    ("proto/shop.proto" "
syntax = 'proto3';
package pb_test.shop;
import 'acme/money.proto';
import 'unit.proto';
import 'google/protobuf/timestamp.proto';
import 'size.proto';
message Line { acme.Money price = 1; size.Size size = 2; google.protobuf.Timestamp at = 3; acme.Unit unit = 4; }
")
    ("proto/shop.lisp" "
(in-package #:pb-test-shop)
(defun price-list (units)
  (make-instance 'line :price (make-instance 'pb-test.acme:money :units units)))
"))
  "The files of a system with schemas: some that import each other, one that isn't a
component, and a Lisp file with the name of a schema.")

(defun count-of (part text)
  "How many times PART occurs in TEXT."
  (loop for start = (search part text) then (search part text :start2 (1+ start))
        while start
        count t))

(deftest systems-have-schemas
    (:suite source :claim "ASDF compiles the schemas of a system, defines each once, and compiles again what a change reaches")
  (call-with-directory
   (lambda (directory)
     (flet ((file (name) (uiop:subpathname directory name))
            (load-it ()
              (let ((*standard-output* (make-broadcast-stream)))
                (handler-bind ((warning #'muffle-warning))
                  (load-system-anew "protocol-beta-test-shop"))))
            (source (&rest path)
              (uiop:read-file-string
               (first (asdf:output-files 'protocol-beta/asdf:generate-op
                                         (asdf:find-component "protocol-beta-test-shop" path)))
               :external-format uiop:*utf-8-external-format*)))
       (loop for (name text) in *system-files*
             do (write-file (file name) text))
       (asdf:load-asd (file "protocol-beta-test-shop.asd"))
       (load-it)
       (expect-equal '(10 2 8 5) (encoded (funcall (find-symbol "PRICE-LIST" "PB-TEST-SHOP") 5)))
       (expect-equal (format nil "Gr~C~Ce" (code-char 246) (code-char 223))
                     (documentation (find-class (find-name "MONEY" "PB-TEST.ACME")) t))
       (let ((money (source "proto" "acme/money")) (shop (source "proto" "shop"))
             (api (source "api" "api")))
         (expect-equal 1 (count-of "(defclass" api))
         (expect (search "(defclass pb-test.acme:unit" money))
         (expect (not (search "(defclass google.protobuf:timestamp" money)))
         (expect (search "(defclass pb-test.acme:money" money))
         (expect (search "(defclass pb-test.size:size" shop))
         (expect (not (search "(defclass pb-test.acme:unit" shop)))
         (expect (not (search "(defclass pb-test.acme:money" shop))))
       ;; A change to a component, then one to a file that is only imported
       (loop for (name text slot package) in '(("proto/acme/money.proto" "syntax = 'proto3'; package pb_test.acme; message Money { int64 units = 1; int32 cents = 3; }"
                                                "CENTS" "PB-TEST.ACME")
                                               ("more/size.proto" "syntax = 'proto3'; package pb_test.size; message Size { int32 width = 2; }"
                                                "WIDTH" "PB-TEST.SIZE"))
             do (expect-equal nil (find-symbol slot package))
                ;; File systems count in seconds.
                (sleep 2)
                (write-file (file name) text)
                (load-it)
                (expect (find-symbol slot package) name))
       (asdf:clear-system "protocol-beta-test-shop")))))
