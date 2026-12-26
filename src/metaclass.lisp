;;;; src/metaclass.lisp

;;;; Copyright (c) 2026 the protocol-beta authors: Claude (Anthropic), author, and "the Phoeron" Colin J.E. Lupton, maintainer
;;;; Released under the MIT License. See protocol-beta/LICENSE for more information.
(in-package #:protocol-beta)

;;; Messages are instances of ordinary classes whose metaclass is
;;; MESSAGE-CLASS.  A slot with a :NUMBER option is a field; its other options
;;; say the rest:
;;;
;;;   :NUMBER      the field number
;;;   :FIELD-TYPE  a scalar type such as :INT32, a message class or an enum
;;;   :LABEL       :OPTIONAL (the default), :REQUIRED or :REPEATED
;;;   :DEFAULT     what an unset field reads as, if not its type's default
;;;   :ONEOF       the name of the oneof the field belongs to
;;;
;;; An unset field is an unbound slot.  Reading it gives the default and leaves
;;; it unset.  Only direct slot definitions carry the options: the fields of a
;;; class are gathered from its precedence list, so nothing depends on how a
;;; Lisp computes effective slot definitions.

(defclass message-class (standard-class)
  ((class-layout :initform nil :accessor cached-layout
                 :documentation "The LAYOUT of this class, once it has been computed."))
  (:documentation "The metaclass of message classes."))

(defmethod c2mop:validate-superclass ((class message-class) (superclass standard-class))
  "Let a message class inherit from ordinary classes, as every one does from MESSAGE."
  t)

(defclass field-slot (c2mop:standard-direct-slot-definition)
  ((field-number :initarg :number :documentation "The field number.")
   (field-type :initarg :field-type :documentation "The type of the field's values.")
   (field-label :initarg :label :documentation ":OPTIONAL, :REQUIRED or :REPEATED.")
   (field-default :initarg :default :documentation "The default given.")
   (field-oneof :initarg :oneof :documentation "The name of the field's oneof."))
  (:documentation "A direct slot definition that describes a field.  An option that
wasn't given leaves its slot unbound."))

#+abcl
(defmethod initialize-instance :after ((slot field-slot) &rest options)
  "Keep the options.  ABCL fills only its own slots of a slot definition, and
ignores the initforms of the rest, so FIELD-SLOT has none."
  (loop for (option fact) in '((:number field-number) (:field-type field-type)
                               (:label field-label) (:default field-default)
                               (:oneof field-oneof))
        do (multiple-value-bind (found value tail) (get-properties options (list option))
             (declare (ignore found))
             (when tail
               (setf (slot-value slot fact) value)))))

(defun slot-fact (slot fact &optional default)
  "The option of SLOT, a FIELD-SLOT, kept in its slot FACT, or DEFAULT."
  (if (slot-boundp slot fact) (slot-value slot fact) default))

(defparameter *field-options* '(:number :field-type :label :default :oneof)
  "The slot options that describe a field.")

(defmethod c2mop:direct-slot-definition-class ((class message-class) &rest initargs)
  "Use FIELD-SLOT for a slot that has any field option."
  (if (loop for (key) on initargs by #'cddr
              thereis (member key *field-options*))
      (find-class 'field-slot)
      (call-next-method)))

;;; The layout of a class: what the codec needs to know, found once

(defstruct (field (:copier nil) (:predicate nil))
  "A field of a message class."
  (name nil :type symbol :read-only t)
  (number 0 :type integer :read-only t)
  (type nil :read-only t)
  (label :optional :type symbol :read-only t)
  (oneof nil :type symbol :read-only t)
  (default nil :read-only t)
  (default-p nil :read-only t))

(defstruct (layout (:copier nil) (:predicate nil))
  "The fields of a message class, in order of field number."
  (fields #() :type simple-vector :read-only t)
  (by-name (make-hash-table :test 'eq) :type hash-table :read-only t))

(defun slot-field (slot)
  "The FIELD that SLOT, a FIELD-SLOT, describes."
  (let ((default-p (slot-boundp slot 'field-default)))
    (make-field :name (c2mop:slot-definition-name slot)
                :number (slot-fact slot 'field-number 0)
                :type (slot-fact slot 'field-type)
                :label (slot-fact slot 'field-label :optional)
                :oneof (slot-fact slot 'field-oneof)
                :default (slot-fact slot 'field-default)
                :default-p default-p)))

(defun compute-layout (class)
  "The LAYOUT of the message class CLASS, inherited fields included."
  (c2mop:ensure-finalized class)
  (let ((layout (make-hash-table :test 'eq))
        (fields '()))
    (dolist (ancestor (c2mop:class-precedence-list class))
      (when (typep ancestor 'message-class)
        (dolist (slot (c2mop:class-direct-slots ancestor))
          (let ((name (c2mop:slot-definition-name slot)))
            (when (and (typep slot 'field-slot) (not (gethash name layout)))
              (let ((field (slot-field slot)))
                (setf (gethash name layout) field)
                (push field fields)))))))
    (make-layout :fields (sort (coerce fields 'simple-vector) #'< :key #'field-number)
                 :by-name layout)))

(defun class-layout (class)
  "The LAYOUT of the message class CLASS, computed the first time it is asked for."
  (or (cached-layout class)
      (setf (cached-layout class) (compute-layout class))))

(defun find-field (class name)
  "The FIELD of the message class CLASS in slot NAME, or NIL."
  (values (gethash name (layout-by-name (class-layout class)))))

(defun forget-layout (class)
  "Forget the computed LAYOUT of CLASS and of every class below it."
  (setf (cached-layout class) nil)
  (mapc #'forget-layout (c2mop:class-direct-subclasses class)))

;;; Setting one member of a oneof clears the others.  Each writer of such a
;;; slot gets an :AFTER method for its class.  Setting a slot by name, with
;;; (SETF SLOT-VALUE), goes round it.

(defun clear-oneof-siblings (message name)
  "Make unbound every slot of MESSAGE in the same oneof as slot NAME but NAME."
  (let* ((class (class-of message))
         (field (find-field class name)))
    (when (and field (field-oneof field))
      (loop for other across (layout-fields (class-layout class))
            when (and (eq (field-oneof other) (field-oneof field))
                      (not (eq (field-name other) name)))
              do (slot-makunbound message (field-name other))))))

(defun add-after-writer (writer class name)
  "Make WRITER, a generic function's name, clear the siblings of slot NAME in
instances of CLASS after it has set the slot."
  (let ((generic-function
          (ensure-generic-function writer :lambda-list '(value object)))
        (specializers (list (find-class t) class)))
    ;; What a method's function is called with depends on the Lisp, and
    ;; closer-mop's ENSURE-METHOD hides that except from two: LispWorks passes
    ;; the generic function's own arguments, and Clasp a list of them and a
    ;; list of the next methods.
    #+(or lispworks clasp)
    (add-method generic-function
                (make-instance 'standard-method
                               :qualifiers '(:after)
                               :specializers specializers
                               :lambda-list '(value object)
                               :function
                               #+lispworks
                               (lambda (value object &rest more)
                                 (declare (ignore value more))
                                 (clear-oneof-siblings object name))
                               #+clasp
                               (lambda (arguments next-methods)
                                 (declare (ignore next-methods))
                                 (clear-oneof-siblings (second arguments) name))))
    #-(or lispworks clasp)
    (c2mop:ensure-method generic-function
                         `(lambda (value object)
                            (declare (ignore value))
                            (clear-oneof-siblings object ',name))
                         :qualifiers '(:after)
                         :specializers specializers)))

(defun install-oneof-writers (class)
  "Give the writers of CLASS's own oneof members the method that clears the rest."
  (dolist (slot (c2mop:class-direct-slots class))
    (when (and (typep slot 'field-slot) (slot-fact slot 'field-oneof))
      (dolist (writer (c2mop:slot-definition-writers slot))
        (add-after-writer writer class (c2mop:slot-definition-name slot))))))

(defmethod initialize-instance :after ((class message-class) &key)
  "Prepare the writers of a new message class."
  (install-oneof-writers class))

(defmethod reinitialize-instance :after ((class message-class) &key)
  "Forget what was computed for a redefined message class, and prepare it again."
  (forget-layout class)
  (install-oneof-writers class))

;;; Messages

(defclass message ()
  ()
  (:documentation "The superclass of every message."))

(defun type-default (type)
  "What an unset field of the scalar TYPE reads as."
  (case type
    (:double 0d0)
    (:float 0f0)
    ((:int32 :int64 :uint32 :uint64 :sint32 :sint64
      :fixed32 :fixed64 :sfixed32 :sfixed64)
     0)
    (:bool nil)
    (:string "")
    (:bytes (make-array 0 :element-type 'octet))
    (t nil)))

(defmethod slot-unbound (class (message message) slot-name)
  "Read an unset field as its default, and leave it unset."
  (let ((field (and (typep class 'message-class) (find-field class slot-name))))
    (cond ((null field) (call-next-method))
          ((not (field-default-p field)) (values (type-default (field-type field))))
          ;; A caller may change what it is given, but not the definition.
          ((typep (field-default field) 'vector) (copy-seq (field-default field)))
          (t (field-default field)))))
