;;;; src/editions.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.

(in-package #:protocol-beta)

;;; What Editions 2024 and 2026 ask of a schema beyond what its encoding needs: the style of
;;; its names, which types other files may use, and how large a declaration may be.  Each
;;; is a feature, so a file can ask for less.

;;; Names

(defun bad-underscores-p (name)
  "True if NAME starts or ends with an underscore, or has one that no letter follows."
  (loop for position = (position #\_ name) then (position #\_ name :start (1+ position))
        while position
          thereis (or (zerop position)
                      (= (1+ position) (length name))
                      (not (alpha-char-p (char name (1+ position)))))))

(defun title-case-problem (name)
  "What keeps NAME from being in TitleCase, or NIL."
  (cond ((find #\_ name) "should be in TitleCase")
        ((not (upper-case-p (char name 0))) "should start with a capital letter")))

(defun snake-case-problem (name upper-p)
  "What keeps NAME from being in lower_snake_case, or with UPPER-P in UPPER_SNAKE_CASE, or
NIL."
  (cond ((if upper-p (some #'lower-case-p name) (some #'upper-case-p name))
         (if upper-p "should be in UPPER_SNAKE_CASE" "should be in lower_snake_case"))
        ((not (alpha-char-p (char name 0))) "should start with a letter")
        ((bad-underscores-p name) "has an underscore that no letter follows, or is at an end")))

(defun member-names (message tables)
  "A hash table with the names of the fields and oneofs of MESSAGE, from TABLES, which has one
for each message that was asked about."
  (or (gethash message tables)
      (let ((names (make-hash-table :test 'equal)))
        (dolist (member (append (message-descriptor-fields message)
                                (message-descriptor-oneofs message)))
          (setf (gethash (descriptor-name member) names) t))
        (setf (gethash message tables) names))))

(defun collision-problem (name names)
  "What keeps NAME, of a field or a oneof, from being safe in generated code beside NAMES, a
hash table with those of its message, or NIL."
  (if (string= name "descriptor")
      "is taken in generated code"
      (loop for (start end) in '(("has_" "") ("get_" "") ("set_" "") ("clear_" "") ("" "_value"))
            for rest-end = (- (length name) (length end))
            do (when (and (prefix-of-p start name)
                          (<= (length start) rest-end)
                          (string= end name :start2 rest-end)
                          (gethash (subseq name (length start) rest-end) names))
                 (return (format nil "can be mistaken in generated code for a part of \"~A\""
                                 (subseq name (length start) rest-end)))))))

(defun style-problem (descriptor tables)
  "What is wrong with the name of DESCRIPTOR by the style it has to follow, or NIL.  TABLES is
for MEMBER-NAMES."
  (let ((name (if (file-descriptor-p descriptor)
                  (file-descriptor-package descriptor)
                  (descriptor-name descriptor))))
    (typecase descriptor
      (file-descriptor (if (string= name "") nil (snake-case-problem name nil)))
      ((or message-descriptor enum-descriptor service-descriptor method-descriptor)
       (title-case-problem name))
      (enum-value-descriptor (snake-case-problem name t))
      ((or field-descriptor oneof-descriptor)
       (or (snake-case-problem name nil)
           (and (eq (feature descriptor :enforce-naming-style) :style2026)
                (collision-problem name (member-names (or (and (field-descriptor-p descriptor)
                                                               (field-descriptor-extendee descriptor))
                                                          (descriptor-parent descriptor))
                                                      tables))))))))

(defun check-style (descriptor tables)
  "Refuse the name of DESCRIPTOR if it isn't in the style that its file asks for.  TABLES is
for MEMBER-NAMES."
  (unless (eq (feature descriptor :enforce-naming-style) :style-legacy)
    (let ((problem (style-problem descriptor tables)))
      (when problem
        (fail-linking descriptor nil "The name \"~A\" ~A.  The feature enforce_naming_style asks for that."
                      (if (file-descriptor-p descriptor)
                          (file-descriptor-package descriptor)
                          (descriptor-name descriptor))
                      problem)))))

;;; Sizes

(defun check-count (descriptor count limit what)
  "Refuse DESCRIPTOR if COUNT, of WHAT it declares, is over LIMIT and its file asks for limits."
  (when (and (> count limit)
             (eq (feature descriptor :enforce-proto-limits) :proto-limits2026))
    (fail-linking descriptor nil "\"~A\" has more than ~D ~A.  The feature enforce_proto_limits asks for fewer."
                  (descriptor-name descriptor) limit what)))

(defun check-counts (descriptor)
  "Refuse DESCRIPTOR if it declares more than Edition 2026 allows."
  (typecase descriptor
    (message-descriptor
     (let ((fields (message-descriptor-fields descriptor))
           (oneofs (message-descriptor-oneofs descriptor))
           (counts (make-hash-table :test 'eq)))
       (check-count descriptor (length fields) 1500 "fields")
       (check-count descriptor (length oneofs) 1000 "oneofs")
       (dolist (field fields)
         (incf (gethash (field-descriptor-oneof field) counts 0)))
       (dolist (oneof oneofs)
         (check-count oneof (gethash oneof counts) 1200 "fields"))))
    (enum-descriptor
     (check-count descriptor (length (enum-descriptor-enum-values descriptor)) 1700 "values"))))

;;; Visibility

(defun type-visibility (type)
  "What stands before TYPE, a message or an enum: :EXPORT, :LOCAL or NIL."
  (if (message-descriptor-p type)
      (message-descriptor-visibility type)
      (enum-descriptor-visibility type)))

(defun nested-p (type)
  "True if TYPE is declared inside a message."
  (message-descriptor-p (descriptor-parent type)))

(defun exported-p (type)
  "True if other files may use TYPE, a message or an enum."
  (ecase (or (type-visibility type) (feature type :default-symbol-visibility))
    ((:export :export-all) t)
    (:export-top-level (not (nested-p type)))
    ((:local :local-all :strict) nil)))

(defun check-visible (descriptor type token)
  "Refuse TYPE, which DESCRIPTOR names at TOKEN, if it is another file's own."
  (when (and type
             (not (eq (descriptor-file type) (descriptor-file descriptor)))
             (not (exported-p type)))
    (fail-linking descriptor token "\"~A\" is local to \"~A\"."
                  (descriptor-full-name type) (descriptor-name (descriptor-file type)))))

(defun namespace-p (message)
  "True if MESSAGE only holds enums: it is local, at the top of its file, and reserves every
number."
  (let ((ranges (message-descriptor-reserved-ranges message)))
    (and (not (nested-p message))
         (not (exported-p message))
         (= (length ranges) 1)
         (= (range-descriptor-start (first ranges)) 1)
         (= (range-descriptor-end (first ranges)) +max-field-number+))))

(defun check-visibility (descriptor)
  "Refuse DESCRIPTOR if it uses a type that is local to another file, or is exported from
inside a message where only types at the top of a file may be."
  (typecase descriptor
    (field-descriptor
     (check-visible descriptor (field-descriptor-extendee descriptor)
                    (field-descriptor-extendee-token descriptor))
     (check-visible descriptor (field-descriptor-reference descriptor)
                    (field-descriptor-type-token descriptor)))
    (method-descriptor
     (check-visible descriptor (method-descriptor-input descriptor)
                    (method-descriptor-input-token descriptor))
     (check-visible descriptor (method-descriptor-output descriptor)
                    (method-descriptor-output-token descriptor)))
    ((or message-descriptor enum-descriptor)
     (when (and (eq (type-visibility descriptor) :export)
                (nested-p descriptor)
                (eq (feature descriptor :default-symbol-visibility) :strict)
                (not (and (enum-descriptor-p descriptor)
                          (namespace-p (descriptor-parent descriptor)))))
       (fail-linking descriptor nil "\"~A\" is inside a message, so it can't be exported from this file."
                     (descriptor-name descriptor))))))

(defun check-edition-rules (file)
  "Refuse FILE, or something in it, if it breaks a rule of Edition 2024 or 2026 that its
features turn on."
  (map-descriptors #'check-counts file)
  (map-descriptors #'check-visibility file)
  (let ((tables (make-hash-table :test 'eq)))
    (map-descriptors (lambda (descriptor) (check-style descriptor tables)) file)))
