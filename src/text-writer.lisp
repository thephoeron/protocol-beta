;;;; src/text-writer.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

(defstruct (text-writer (:include message-writer) (:conc-name writer-) (:copier nil) (:predicate nil)
                        (:constructor nil))
  "What writing JSON and the text format have in common: whether missing required fields are
errors."
  (check-required-p t :read-only t))
