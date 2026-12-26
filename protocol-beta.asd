;;;; protocol-beta.asd

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:protocol-beta-system
  (:use #:cl #:asdf #:uiop))

(in-package #:protocol-beta-system)

(defsystem "protocol-beta"
  :name "PROTOCOL-BETA"
  :description "Native, portable Protocol Buffers for Common Lisp."
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :mailto "thephoeron@protonmail.com"
  :homepage "https://github.com/thephoeron/protocol-beta"
  :source-control (:git "https://github.com/thephoeron/protocol-beta.git")
  :bug-tracker "https://github.com/thephoeron/protocol-beta/issues"
  :version (:read-file-form "VERSION")
  :license "MIT"
  :depends-on ("babel" "cl-base64" "closer-mop" "shasht")
  :serial t
  :pathname "src/"
  :components ((:file "package")
               (:file "conditions")
               (:file "floats")
               (:file "text")
               (:file "reader")
               (:file "writer")
               (:file "enums")
               (:file "metaclass")
               (:file "fields")
               (:file "decoder")
               (:file "encoder")
               (:file "merge")
               (:file "tokenizer")
               (:file "descriptors")
               (:file "parser")
               (:file "bundled")
               (:file "linker")
               (:file "options")
               (:file "checks")
               (:file "editions")
               (:file "names")
               (:file "classes")
               (:file "source")
               (:file "well-known-types")
               (:file "well-known")
               (:file "digits")
               (:file "text-reader")
               (:file "text-writer")
               (:file "json-reader")
               (:file "json-forms")
               (:file "decode-json")
               (:file "encode-json")
               (:file "text-forms")
               (:file "decode-text")
               (:file "encode-text")
               (:file "streams"))
  :in-order-to ((test-op (test-op "protocol-beta/test"))))

(defsystem "protocol-beta/asdf"
  :name "PROTOCOL-BETA/ASDF"
  :description "Protocol Buffers schemas as components of ASDF systems."
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :version (:read-file-form "VERSION")
  :license "MIT"
  :depends-on ("protocol-beta")
  :pathname "src/"
  :components ((:file "asdf")))

(defsystem "protocol-beta/benchmark"
  :name "PROTOCOL-BETA/BENCHMARK"
  :description "How long PROTOCOL-BETA takes to decode and encode."
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :version (:read-file-form "VERSION")
  :license "MIT"
  :depends-on ("protocol-beta")
  :serial t
  :pathname "benchmark/"
  :components ((:file "package")
               (:file "benchmark")))

(defsystem "protocol-beta/test"
  :name "PROTOCOL-BETA/TEST"
  :description "The cl-falsify test suite of PROTOCOL-BETA."
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :version (:read-file-form "VERSION")
  :license "MIT"
  :depends-on ("protocol-beta" "protocol-beta/asdf" "closer-mop" "cl-falsify")
  :serial t
  :pathname "t/"
  :components ((:file "package")
               (:file "suite")
               (:file "wire")
               (:file "floats")
               (:file "text")
               (:file "metaclass")
               (:file "descriptors")
               (:file "schemas")
               (:file "messages")
               (:file "classes")
               (:file "extensions")
               (:file "conformance")
               (:file "source")
               (:file "well-known")
               (:file "json")
               (:file "text-format")
               (:file "streams")
               (:file "docs"))
  :perform (test-op (op c)
             (symbol-call '#:cl-falsify '#:test-system
                          "PROTOCOL-BETA-TEST:ALL")))
