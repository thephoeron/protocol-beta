;;;; t/metaclass.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta-test)

;;; The design of messages rests on what these tests claim about a Lisp's
;;; object system.  They use Biscuit's PublicKey, a message with a oneof, and
;;; classes made while the program runs.

(defclass public-key (protocol-beta:message)
  ((algorithm :accessor algorithm :initarg :algorithm
              :number 1 :field-type :int32 :label :required
              :documentation "Which signature algorithm the key is for.")
   (key :accessor key :initarg :key
        :number 2 :field-type :bytes :label :required
        :documentation "The key's octets.")
   (remark :accessor remark :initform "plain"
         :documentation "An ordinary slot, not a field."))
  (:metaclass protocol-beta:message-class)
  (:documentation "Biscuit's PublicKey message."))

(defclass choice (protocol-beta:message)
  ((left :accessor left :initarg :left :number 4 :field-type :int32 :oneof side :default -5
         :documentation "One side.")
   (right :accessor right :initarg :right :number 2 :field-type :string :oneof side :default "none"
          :documentation "The other side.")
   (middle :accessor middle :initarg :middle :number 3 :field-type :bool
           :documentation "A field outside the oneof.")
   (other :accessor other :number 1 :field-type :double :oneof elsewhere :default :infinity
          :documentation "The only member of another oneof."))
  (:metaclass protocol-beta:message-class)
  (:documentation "A message with two oneofs, and defaults of several kinds."))

(defclass narrower-choice (choice)
  ((extra :accessor extra :number 9 :field-type :uint64 :label :repeated
          :documentation "A field the superclass doesn't have.")
   (middle :accessor middle :initarg :middle :number 3 :field-type :bool :default t
           :documentation "The superclass's field, with another default."))
  (:metaclass protocol-beta:message-class)
  (:documentation "A message class that inherits fields."))

(defclass message-user (protocol-beta:message)
  ((stray :accessor stray :documentation "An ordinary slot without a value."))
  (:documentation "An ordinary class that inherits from MESSAGE."))

(defun layout-summary (class-name)
  "The number, name, type and label of each field of the class CLASS-NAME."
  (map 'list (lambda (field)
               (list (protocol-beta::field-number field) (protocol-beta::field-name field)
                     (protocol-beta::field-type field) (protocol-beta::field-label field)))
       (protocol-beta::layout-fields (protocol-beta::class-layout (find-class class-name)))))

(deftest slot-options-are-kept
    (:suite metaclass :claim "Field facts written in a plain DEFCLASS are found again, in order of number")
  (expect-equal '((1 algorithm :int32 :required) (2 key :bytes :required))
                (layout-summary 'public-key))
  (expect-equal '((1 other :double :optional) (2 right :string :optional)
                  (3 middle :bool :optional) (4 left :int32 :optional))
                (layout-summary 'choice))
  (expect-equal '((1 other :double :optional) (2 right :string :optional)
                  (3 middle :bool :optional) (4 left :int32 :optional)
                  (9 extra :uint64 :repeated))
                (layout-summary 'narrower-choice)))

(deftest unset-fields-read-as-defaults
    (:suite metaclass :claim "An unset field reads as its default through accessor and SLOT-VALUE, and stays unset")
  (let ((key (make-instance 'public-key)) (choice (make-instance 'choice)))
    (expect-equal 0 (algorithm key))
    (expect-equal 0 (slot-value key 'algorithm))
    (expect-equal 0 (length (key key)))
    (expect-equal -5 (left choice))
    (expect-equal "none" (right choice))
    (expect-equal nil (middle choice))
    (expect-equal :infinity (protocol-beta:classify-float (other choice)))
    (expect-equal "plain" (remark key))
    (expect-equal t (middle (make-instance 'narrower-choice)))
    (dolist (slot '(algorithm key)) (expect (not (slot-boundp key slot))))
    (dolist (slot '(left right middle other)) (expect (not (slot-boundp choice slot))))))

(deftest defaults-are-not-shared
    (:suite metaclass :claim "Changing a string read as a default changes no later default")
  (let ((choice (make-instance 'choice)))
    (setf (char (right choice) 0) #\X)
    ;; Not compared with "none": a compiler may make that literal and the
    ;; default one string.
    (expect-equal #\n (char (right choice) 0))))

(deftest set-fields-keep-their-values
    (:suite metaclass :claim "Set fields read as set, false and zero included, and can be unset again")
  (let ((choice (make-instance 'choice :middle nil)) (key (make-instance 'public-key :algorithm 0)))
    (expect (slot-boundp choice 'middle))
    (expect (slot-boundp key 'algorithm))
    (setf (algorithm key) 7)
    (expect-equal 7 (algorithm key))
    (slot-makunbound key 'algorithm)
    (expect-equal 0 (algorithm key))
    (expect (not (slot-boundp key 'algorithm)))))

(deftest unbound-ordinary-slots
    (:suite metaclass :claim "An unbound slot that is no field signals UNBOUND-SLOT as usual")
  (let ((key (make-instance 'public-key)))
    (slot-makunbound key 'remark)
    (expect-signals unbound-slot (remark key))))

(deftest oneof-members-exclude-each-other
    (:suite metaclass :trials 300 :evidence (:max-failure-rate 1/100)
     :claim "After any run of settings, only the last member set of each oneof is set")
  (with-factors ((class (one-of '(choice narrower-choice)))
                 (settings (list-of (one-of '(left right middle other)) :min-length 1)))
    (let ((message (make-instance class)))
      (dolist (name settings)
        (funcall (fdefinition (list 'setf name)) 1 message))
      (flet ((expected-p (name rivals)
               (let ((last (find-if (lambda (setting) (member setting rivals)) settings
                                    :from-end t)))
                 (eq last name))))
        (expect-equal (expected-p 'left '(left right)) (and (slot-boundp message 'left) t))
        (expect-equal (expected-p 'right '(left right)) (and (slot-boundp message 'right) t))
        (expect-equal (and (member 'middle settings) t) (and (slot-boundp message 'middle) t))
        (expect-equal (and (member 'other settings) t) (and (slot-boundp message 'other) t))))))

(defun make-class (name &rest slots)
  "Make the message class NAME while the program runs, with SLOTS: canonical
slot specifications."
  (c2mop:ensure-class name :direct-superclasses (list (find-class 'protocol-beta:message))
                           :metaclass (find-class 'protocol-beta:message-class)
                           :direct-slots slots))

(defun slot-specification (name number type &rest options)
  "A canonical slot specification for a field with an accessor NAME."
  (list* :name name :readers (list name) :writers (list (list 'setf name))
         :initargs (list (intern (symbol-name name) '#:keyword))
         :number number :field-type type options))

(defun call (name &rest arguments)
  "Call the function NAME, which exists only once a test has made its class.
A compiler that sees such a name in a call warns that it is undefined."
  (apply (fdefinition name) arguments))

(deftest classes-made-at-run-time
    (:suite metaclass :claim "A class made with ENSURE-CLASS behaves as one written with DEFCLASS")
  (make-class 'made-message
              (slot-specification 'made-count 3 :int64 :default 42)
              (slot-specification 'made-a 1 :int32 :oneof 'made)
              (slot-specification 'made-b 2 :int32 :oneof 'made))
  (expect-equal '((1 made-a :int32 :optional) (2 made-b :int32 :optional) (3 made-count :int64 :optional))
                (layout-summary 'made-message))
  (let ((message (make-instance 'made-message :made-a 5)))
    (expect-equal 42 (call 'made-count message))
    (expect-equal 5 (call 'made-a message))
    (call '(setf made-b) 6 message)
    (expect (not (slot-boundp message 'made-a)))
    (expect-equal 6 (call 'made-b message))))

(deftest redefinition
    (:suite metaclass :claim "Redefining a class replaces its fields, in its subclasses too")
  (make-class 'changing (slot-specification 'changing-a 1 :int32 :default 1))
  (c2mop:ensure-class 'changing-below :direct-superclasses (list (find-class 'changing))
                                      :metaclass (find-class 'protocol-beta:message-class)
                                      :direct-slots (list (slot-specification 'changing-c 9 :bool)))
  (expect-equal '((1 changing-a :int32 :optional) (9 changing-c :bool :optional))
                (layout-summary 'changing-below))
  (make-class 'changing
              (slot-specification 'changing-a 5 :int32 :default 2)
              (slot-specification 'changing-b 6 :string))
  (expect-equal '((5 changing-a :int32 :optional) (6 changing-b :string :optional))
                (layout-summary 'changing))
  (expect-equal '((5 changing-a :int32 :optional) (6 changing-b :string :optional)
                  (9 changing-c :bool :optional))
                (layout-summary 'changing-below))
  (expect-equal 2 (call 'changing-a (make-instance 'changing-below))))

(deftest messages-of-a-redefined-class
    (:suite metaclass :claim "A message made before its class was redefined keeps its values and is encoded and decoded by the new definition")
  (make-class 'moving (slot-specification 'moving-a 1 :int32) (slot-specification 'moving-b 2 :string)
              (slot-specification 'moving-c 3 'moving) (slot-specification 'moving-d 4 :int32 :oneof 'way))
  (let ((messages (loop repeat 3
                        collect (protocol-beta:decode-message
                                 'moving (octets 8 5 18 1 97 26 5 8 6 248 1 2 32 9 248 1 1)))))
    ;; A new number and type, a slot fewer, a slot more and a longer oneof
    (make-class 'moving (slot-specification 'moving-e 2 :int32 :default 3) (slot-specification 'moving-a 7 :sint32)
                (slot-specification 'moving-c 3 'moving) (slot-specification 'moving-d 4 :int32 :oneof 'way)
                (slot-specification 'moving-f 5 :int32 :oneof 'way))
    (destructuring-bind (first second third) messages
      (expect-equal '(26 5 56 12 248 1 2 32 9 56 10 248 1 1)
                    (coerce (protocol-beta:encode-message first) 'list))
      (expect-equal '(5 3 6) (list (call 'moving-a second) (call 'moving-e second)
                                   (call 'moving-a (call 'moving-c second))))
      (call '(setf moving-f) 1 second)
      (expect-equal nil (protocol-beta:field-set-p second 'moving-d))
      (protocol-beta:merge-message third (protocol-beta:decode-message 'moving (octets 16 1 40 2)))
      (expect-equal '(16 1 26 5 56 12 248 1 2 40 2 56 10 248 1 1)
                    (coerce (protocol-beta:encode-message third) 'list)))))

(deftest initforms-are-kept
    (:suite metaclass :claim "The initial value of a slot that is no field is in every new message, a decoded one too")
  (make-class 'filled (slot-specification 'filled-a 1 :int32)
              (list :name 'note :initform "new" :initfunction (constantly "new")))
  (dolist (message (list (make-instance 'filled) (protocol-beta:decode-message 'filled (octets))))
    (expect-equal "new" (slot-value message 'note))))

(deftest messages-are-initialized-again
    (:suite metaclass :claim "Initializing a message again keeps what it holds, its unknown fields and extensions too")
  (let ((message (protocol-beta:decode-message 'extended (octets 8 5 248 1 1))))
    (expect (protocol-beta::layout-bare-p (protocol-beta::class-layout (find-class 'extended))))
    (expect (eq message (shared-initialize message t)))
    (expect-equal '(8 5 248 1 1) (coerce (protocol-beta:encode-message message) 'list))))

(deftest plain-classes-stay-out
    (:suite metaclass :claim "Only message classes have fields, and a message class can inherit from an ordinary one")
  (expect (typep (find-class 'choice) 'protocol-beta:message-class))
  (expect (not (typep (find-class 'protocol-beta:message) 'protocol-beta:message-class)))
  (expect (subtypep 'narrower-choice 'protocol-beta:message))
  (expect-equal nil (protocol-beta::find-field (find-class 'public-key) 'remark)))

(defclass mixture (message-user)
  ()
  (:documentation "An ordinary class below a message class's ordinary superclass."))

(deftest ordinary-classes-below
    (:suite metaclass :claim "An ordinary class can inherit from MESSAGE; its unbound slots are no fields")
  (expect-signals unbound-slot (stray (make-instance 'mixture)))
  (expect-no-signal (reinitialize-instance (find-class 'message-user))))

(deftest siblings-of-no-oneof
    (:suite metaclass :claim "Clearing siblings does nothing for a slot outside every oneof")
  (let ((choice (make-instance 'choice :left 1 :middle t)))
    (protocol-beta::clear-oneof-siblings choice 'middle)
    (protocol-beta::clear-oneof-siblings choice 'no-such-slot)
    (expect-equal 1 (left choice))))

(deftest scalar-defaults
    (:suite metaclass :claim "Each scalar type's own default is zero, false or empty")
  (loop for (type default) in '((:double 0d0) (:float 0f0) (:int32 0) (:int64 0) (:uint32 0)
                                (:uint64 0) (:sint32 0) (:sint64 0) (:fixed32 0) (:fixed64 0)
                                (:sfixed32 0) (:sfixed64 0) (:bool nil) (:string ""))
        do (expect-equal default (protocol-beta::type-default type)))
  (expect-equal 0 (length (protocol-beta::type-default :bytes)))
  (expect-equal nil (protocol-beta::type-default 'public-key)))
