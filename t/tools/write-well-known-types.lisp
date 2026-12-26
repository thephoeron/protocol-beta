;;;; t/tools/write-well-known-types.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
;;;; Write src/well-known-types.lisp again, after a change to Google's schemas in
;;;; proto/ or to SCHEMA-SOURCE.  From the repository root:
;;;;   sbcl --non-interactive --no-userinit --load t/tools/write-well-known-types.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:getcwd) asdf:*central-registry*)
(ql:quickload "protocol-beta/test" :silent t)

(let ((source (uiop:symbol-call '#:protocol-beta-test '#:well-known-source)))
  (with-open-file (stream (merge-pathnames "src/well-known-types.lisp" (uiop:getcwd))
                          :direction :output :if-exists :supersede
                          :external-format uiop:*utf-8-external-format*)
    (write-string source stream)))
