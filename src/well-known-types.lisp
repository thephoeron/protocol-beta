;;;; src/well-known-types.lisp

;;;; Google's well-known types.  t/tools/write-well-known-types.lisp makes this file
;;;; from the schemas in proto/google/protobuf/; change that instead of this.

;;;; The documentation is Google's, Copyright 2008 Google Inc., under the licence in
;;;; proto/LICENSE.

(in-package #:cl-user)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (protocol-beta:ensure-schema-package '#:google.protobuf
    '(#:syntax
      #:field.kind
      #:field.cardinality
      #:null-value
      #:any
      #:type-url
      #:value
      #:source-context
      #:file-name
      #:type
      #:name
      #:fields
      #:field
      #:oneofs
      #:options
      #:option
      #:edition
      #:kind
      #:cardinality
      #:number
      #:oneof-index
      #:packed
      #:json-name
      #:default-value
      #:enum
      #:enumvalue
      #:enum-value
      #:api
      #:methods
      #:method
      #:version
      #:mixins
      #:mixin
      #:request-type-url
      #:request-streaming
      #:response-type-url
      #:response-streaming
      #:root
      #:duration
      #:seconds
      #:nanos
      #:empty
      #:field-mask
      #:paths
      #:struct
      #:number-value
      #:string-value
      #:bool-value
      #:struct-value
      #:list-value
      #:values
      #:timestamp
      #:double-value
      #:float-value
      #:int64-value
      #:u-int64-value
      #:int32-value
      #:u-int32-value
      #:bytes-value)))

(protocol-beta:ensure-enum 'google.protobuf:syntax
  '((:syntax-proto2 0)
    (:syntax-proto3 1)
    (:syntax-editions 2))
  :schema-name "google.protobuf.Syntax"
  :documentation "The syntax in which a protocol buffer element is defined.")

(protocol-beta:ensure-enum 'google.protobuf:field.kind
  '((:type-unknown 0)
    (:type-double 1)
    (:type-float 2)
    (:type-int64 3)
    (:type-uint64 4)
    (:type-int32 5)
    (:type-fixed64 6)
    (:type-fixed32 7)
    (:type-bool 8)
    (:type-string 9)
    (:type-group 10)
    (:type-message 11)
    (:type-bytes 12)
    (:type-uint32 13)
    (:type-enum 14)
    (:type-sfixed32 15)
    (:type-sfixed64 16)
    (:type-sint32 17)
    (:type-sint64 18))
  :schema-name "google.protobuf.Field.Kind"
  :documentation "Basic field types.")

(protocol-beta:ensure-enum 'google.protobuf:field.cardinality
  '((:cardinality-unknown 0)
    (:cardinality-optional 1)
    (:cardinality-required 2)
    (:cardinality-repeated 3))
  :schema-name "google.protobuf.Field.Cardinality"
  :documentation "Whether a field is optional, required, or repeated.")

(protocol-beta:ensure-enum 'google.protobuf:null-value
  '((:null-value 0))
  :schema-name "google.protobuf.NullValue"
  :documentation "Represents a JSON `null`.

`NullValue` is a sentinel, using an enum with only one value to represent
the null value for the `Value` type union.

A field of type `NullValue` with any value other than `0` is considered
invalid. Most ProtoJSON serializers will emit a `Value` with a `null_value`
set as a JSON `null` regardless of the integer value, and so will round trip
to a `0` value.")

(defclass google.protobuf:any (protocol-beta:message)
  ((google.protobuf:type-url :accessor google.protobuf:type-url :initarg :type-url
    :number 1 :field-type :string :presence :implicit
    :documentation "Identifies the type of the serialized Protobuf message with a URI reference
consisting of a prefix ending in a slash and the fully-qualified type name.

Example: type.googleapis.com/google.protobuf.StringValue

This string must contain at least one `/` character, and the content after
the last `/` must be the fully-qualified name of the type in canonical
form, without a leading dot. Do not write a scheme on these URI references
so that clients do not attempt to contact them.

The prefix is arbitrary and Protobuf implementations are expected to
simply strip off everything up to and including the last `/` to identify
the type. `type.googleapis.com/` is a common default prefix that some
legacy implementations require. This prefix does not indicate the origin of
the type, and URIs containing it are not expected to respond to any
requests.

All type URL strings must be legal URI references with the additional
restriction (for the text format) that the content of the reference
must consist only of alphanumeric characters, percent-encoded escapes, and
characters in the following set (not including the outer backticks):
`/-.~_!$&()*+,;=`. Despite our allowing percent encodings, implementations
should not unescape them to prevent confusion with existing parsers. For
example, `type.googleapis.com%2FFoo` should be rejected.

In the original design of `Any`, the possibility of launching a type
resolution service at these type URLs was considered but Protobuf never
implemented one and considers contacting these URLs to be problematic and
a potential security issue. Do not attempt to contact type URLs.")
   (google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 2 :field-type :bytes :presence :implicit
    :documentation "Holds a Protobuf serialization of the type described by type_url."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Any")
  (:documentation "`Any` contains an arbitrary serialized protocol buffer message along with a
URL that describes the type of the serialized message.

In its binary encoding, an `Any` is an ordinary message; but in other wire
forms like JSON, it has a special encoding. The format of the type URL is
described on the `type_url` field.

Protobuf APIs provide utilities to interact with `Any` values:

- A 'pack' operation accepts a message and constructs a generic `Any` wrapper
around it.
- An 'unpack' operation reads the content of an `Any` message, either into an
existing message or a new one. Unpack operations must check the type of the
value they unpack against the declared `type_url`.
- An 'is' operation decides whether an `Any` contains a message of the given
type, i.e. whether it can 'unpack' that type.

The JSON format representation of an `Any` follows one of these cases:

- For types without special-cased JSON encodings, the JSON format
representation of the `Any` is the same as that of the message, with an
additional `@type` field which contains the type URL.
- For types with special-cased JSON encodings (typically called 'well-known'
types, listed in https://protobuf.dev/programming-guides/json/#any), the
JSON format representation has a key `@type` which contains the type URL
and a key `value` which contains the JSON-serialized value.

The text format representation of an `Any` is like a message with one field
whose name is the type URL in brackets. For example, an `Any` containing a
`foo.Bar` message may be written `[type.googleapis.com/foo.Bar] { a: 2 }`."))

(defclass google.protobuf:source-context (protocol-beta:message)
  ((google.protobuf:file-name :accessor google.protobuf:file-name :initarg :file-name
    :number 1 :field-type :string :presence :implicit
    :documentation "The path-qualified name of the .proto file that contained the associated
protobuf element.  For example: `\"google/protobuf/source_context.proto\"`."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.SourceContext")
  (:documentation "`SourceContext` represents information about the source of a
protobuf element, like the file in which it is defined."))

(defclass google.protobuf:type (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "The fully qualified message name.")
   (google.protobuf:fields :accessor google.protobuf:fields :initarg :fields
    :number 2 :field-type google.protobuf:field :label :repeated
    :documentation "The list of fields.")
   (google.protobuf:oneofs :accessor google.protobuf:oneofs :initarg :oneofs
    :number 3 :field-type :string :label :repeated
    :documentation "The list of types appearing in `oneof` definitions in this type.")
   (google.protobuf:options :accessor google.protobuf:options :initarg :options
    :number 4 :field-type google.protobuf:option :label :repeated
    :documentation "The protocol buffer options.")
   (google.protobuf:source-context :accessor google.protobuf:source-context :initarg :source-context
    :number 5 :field-type google.protobuf:source-context
    :documentation "The source context.")
   (google.protobuf:syntax :accessor google.protobuf:syntax :initarg :syntax
    :number 6 :field-type google.protobuf:syntax :presence :implicit
    :documentation "The source syntax.")
   (google.protobuf:edition :accessor google.protobuf:edition :initarg :edition
    :number 7 :field-type :string :presence :implicit
    :documentation "The source edition string, only valid when syntax is SYNTAX_EDITIONS."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Type")
  (:documentation "A protocol buffer message type.

New usages of this message as an alternative to DescriptorProto are strongly
discouraged. This message does not reliability preserve all information
necessary to model the schema and preserve semantics. Instead make use of
FileDescriptorSet which preserves the necessary information."))

(defclass google.protobuf:field (protocol-beta:message)
  ((google.protobuf:kind :accessor google.protobuf:kind :initarg :kind
    :number 1 :field-type google.protobuf:field.kind :presence :implicit
    :documentation "The field type.")
   (google.protobuf:cardinality :accessor google.protobuf:cardinality :initarg :cardinality
    :number 2 :field-type google.protobuf:field.cardinality :presence :implicit
    :documentation "The field cardinality.")
   (google.protobuf:number :accessor google.protobuf:number :initarg :number
    :number 3 :field-type :int32 :presence :implicit
    :documentation "The field number.")
   (google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 4 :field-type :string :presence :implicit
    :documentation "The field name.")
   (google.protobuf:type-url :accessor google.protobuf:type-url :initarg :type-url
    :number 6 :field-type :string :presence :implicit
    :documentation "The field type URL, without the scheme, for message or enumeration
types. Example: `\"type.googleapis.com/google.protobuf.Timestamp\"`.")
   (google.protobuf:oneof-index :accessor google.protobuf:oneof-index :initarg :oneof-index
    :number 7 :field-type :int32 :presence :implicit
    :documentation "The index of the field type in `Type.oneofs`, for message or enumeration
types. The first type has index 1; zero means the type is not in the list.")
   (google.protobuf:packed :accessor google.protobuf:packed :initarg :packed
    :number 8 :field-type :bool :presence :implicit
    :documentation "Whether to use alternative packed wire representation.")
   (google.protobuf:options :accessor google.protobuf:options :initarg :options
    :number 9 :field-type google.protobuf:option :label :repeated
    :documentation "The protocol buffer options.")
   (google.protobuf:json-name :accessor google.protobuf:json-name :initarg :json-name
    :number 10 :field-type :string :presence :implicit
    :documentation "The field JSON name.")
   (google.protobuf:default-value :accessor google.protobuf:default-value :initarg :default-value
    :number 11 :field-type :string :presence :implicit
    :documentation "The string value of the default value of this field. Proto2 syntax only."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Field")
  (:documentation "A single field of a message type.

New usages of this message as an alternative to FieldDescriptorProto are
strongly discouraged. This message does not reliability preserve all
information necessary to model the schema and preserve semantics. Instead
make use of FileDescriptorSet which preserves the necessary information."))

(defclass google.protobuf:enum (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "Enum type name.")
   (google.protobuf:enumvalue :accessor google.protobuf:enumvalue :initarg :enumvalue
    :number 2 :field-type google.protobuf:enum-value :label :repeated
    :documentation "Enum value definitions.")
   (google.protobuf:options :accessor google.protobuf:options :initarg :options
    :number 3 :field-type google.protobuf:option :label :repeated
    :documentation "Protocol buffer options.")
   (google.protobuf:source-context :accessor google.protobuf:source-context :initarg :source-context
    :number 4 :field-type google.protobuf:source-context
    :documentation "The source context.")
   (google.protobuf:syntax :accessor google.protobuf:syntax :initarg :syntax
    :number 5 :field-type google.protobuf:syntax :presence :implicit
    :documentation "The source syntax.")
   (google.protobuf:edition :accessor google.protobuf:edition :initarg :edition
    :number 6 :field-type :string :presence :implicit
    :documentation "The source edition string, only valid when syntax is SYNTAX_EDITIONS."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Enum")
  (:documentation "Enum type definition.

New usages of this message as an alternative to EnumDescriptorProto are
strongly discouraged. This message does not reliability preserve all
information necessary to model the schema and preserve semantics. Instead
make use of FileDescriptorSet which preserves the necessary information."))

(defclass google.protobuf:enum-value (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "Enum value name.")
   (google.protobuf:number :accessor google.protobuf:number :initarg :number
    :number 2 :field-type :int32 :presence :implicit
    :documentation "Enum value number.")
   (google.protobuf:options :accessor google.protobuf:options :initarg :options
    :number 3 :field-type google.protobuf:option :label :repeated
    :documentation "Protocol buffer options."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.EnumValue")
  (:documentation "Enum value definition.

New usages of this message as an alternative to EnumValueDescriptorProto are
strongly discouraged. This message does not reliability preserve all
information necessary to model the schema and preserve semantics. Instead
make use of FileDescriptorSet which preserves the necessary information."))

(defclass google.protobuf:option (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "The option's name. For protobuf built-in options (options defined in
descriptor.proto), this is the short name. For example, `\"map_entry\"`.
For custom options, it should be the fully-qualified name. For example,
`\"google.api.http\"`.")
   (google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 2 :field-type google.protobuf:any
    :documentation "The option's value packed in an Any message. If the value is a primitive,
the corresponding wrapper type defined in google/protobuf/wrappers.proto
should be used. If the value is an enum, it should be stored as an int32
value using the google.protobuf.Int32Value type."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Option")
  (:documentation "A protocol buffer option, which can be attached to a message, field,
enumeration, etc.

New usages of this message as an alternative to FileOptions, MessageOptions,
FieldOptions, EnumOptions, EnumValueOptions, ServiceOptions, or MethodOptions
are strongly discouraged."))

(defclass google.protobuf:api (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "The fully qualified name of this interface, including package name
followed by the interface's simple name.")
   (google.protobuf:methods :accessor google.protobuf:methods :initarg :methods
    :number 2 :field-type google.protobuf:method :label :repeated
    :documentation "The methods of this interface, in unspecified order.")
   (google.protobuf:options :accessor google.protobuf:options :initarg :options
    :number 3 :field-type google.protobuf:option :label :repeated
    :documentation "Any metadata attached to the interface.")
   (google.protobuf:version :accessor google.protobuf:version :initarg :version
    :number 4 :field-type :string :presence :implicit
    :documentation "A version string for this interface. If specified, must have the form
`major-version.minor-version`, as in `1.10`. If the minor version is
omitted, it defaults to zero. If the entire version field is empty, the
major version is derived from the package name, as outlined below. If the
field is not empty, the version in the package name will be verified to be
consistent with what is provided here.

The versioning schema uses [semantic
versioning](http://semver.org) where the major version number
indicates a breaking change and the minor version an additive,
non-breaking change. Both version numbers are signals to users
what to expect from different versions, and should be carefully
chosen based on the product plan.

The major version is also reflected in the package name of the
interface, which must end in `v<major-version>`, as in
`google.feature.v1`. For major versions 0 and 1, the suffix can
be omitted. Zero major versions must only be used for
experimental, non-GA interfaces.")
   (google.protobuf:source-context :accessor google.protobuf:source-context :initarg :source-context
    :number 5 :field-type google.protobuf:source-context
    :documentation "Source context for the protocol buffer service represented by this
message.")
   (google.protobuf:mixins :accessor google.protobuf:mixins :initarg :mixins
    :number 6 :field-type google.protobuf:mixin :label :repeated
    :documentation "Included interfaces. See [Mixin][].")
   (google.protobuf:syntax :accessor google.protobuf:syntax :initarg :syntax
    :number 7 :field-type google.protobuf:syntax :presence :implicit
    :documentation "The source syntax of the service.")
   (google.protobuf:edition :accessor google.protobuf:edition :initarg :edition
    :number 8 :field-type :string :presence :implicit
    :documentation "The source edition string, only valid when syntax is SYNTAX_EDITIONS."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Api")
  (:documentation "Api is a light-weight descriptor for an API Interface.

Interfaces are also described as \"protocol buffer services\" in some contexts,
such as by the \"service\" keyword in a .proto file, but they are different
from API Services, which represent a concrete implementation of an interface
as opposed to simply a description of methods and bindings. They are also
sometimes simply referred to as \"APIs\" in other contexts, such as the name of
this message itself. See https://cloud.google.com/apis/design/glossary for
detailed terminology.

New usages of this message as an alternative to ServiceDescriptorProto are
strongly discouraged. This message does not reliability preserve all
information necessary to model the schema and preserve semantics. Instead
make use of FileDescriptorSet which preserves the necessary information."))

(defclass google.protobuf:method (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "The simple name of this method.")
   (google.protobuf:request-type-url :accessor google.protobuf:request-type-url :initarg :request-type-url
    :number 2 :field-type :string :presence :implicit
    :documentation "A URL of the input message type.")
   (google.protobuf:request-streaming :accessor google.protobuf:request-streaming :initarg :request-streaming
    :number 3 :field-type :bool :presence :implicit
    :documentation "If true, the request is streamed.")
   (google.protobuf:response-type-url :accessor google.protobuf:response-type-url :initarg :response-type-url
    :number 4 :field-type :string :presence :implicit
    :documentation "The URL of the output message type.")
   (google.protobuf:response-streaming :accessor google.protobuf:response-streaming :initarg :response-streaming
    :number 5 :field-type :bool :presence :implicit
    :documentation "If true, the response is streamed.")
   (google.protobuf:options :accessor google.protobuf:options :initarg :options
    :number 6 :field-type google.protobuf:option :label :repeated
    :documentation "Any metadata attached to the method.")
   (google.protobuf:syntax :accessor google.protobuf:syntax :initarg :syntax
    :number 7 :field-type google.protobuf:syntax :presence :implicit
    :documentation "The source syntax of this method.

This field should be ignored, instead the syntax should be inherited from
Api. This is similar to Field and EnumValue.")
   (google.protobuf:edition :accessor google.protobuf:edition :initarg :edition
    :number 8 :field-type :string :presence :implicit
    :documentation "The source edition string, only valid when syntax is SYNTAX_EDITIONS.

This field should be ignored, instead the edition should be inherited from
Api. This is similar to Field and EnumValue."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Method")
  (:documentation "Method represents a method of an API interface.

New usages of this message as an alternative to MethodDescriptorProto are
strongly discouraged. This message does not reliability preserve all
information necessary to model the schema and preserve semantics. Instead
make use of FileDescriptorSet which preserves the necessary information."))

(defclass google.protobuf:mixin (protocol-beta:message)
  ((google.protobuf:name :accessor google.protobuf:name :initarg :name
    :number 1 :field-type :string :presence :implicit
    :documentation "The fully qualified name of the interface which is included.")
   (google.protobuf:root :accessor google.protobuf:root :initarg :root
    :number 2 :field-type :string :presence :implicit
    :documentation "If non-empty specifies a path under which inherited HTTP paths
are rooted."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Mixin")
  (:documentation "Declares an API Interface to be included in this interface. The including
interface must redeclare all the methods from the included interface, but
documentation and options are inherited as follows:

- If after comment and whitespace stripping, the documentation
string of the redeclared method is empty, it will be inherited
from the original method.

- Each annotation belonging to the service config (http,
visibility) which is not set in the redeclared method will be
inherited.

- If an http annotation is inherited, the path pattern will be
modified as follows. Any version prefix will be replaced by the
version of the including interface plus the [root][] path if
specified.

Example of a simple mixin:

package google.acl.v1;
service AccessControl {
// Get the underlying ACL object.
rpc GetAcl(GetAclRequest) returns (Acl) {
option (google.api.http).get = \"/v1/{resource=**}:getAcl\";
}
}

package google.storage.v2;
service Storage {
rpc GetAcl(GetAclRequest) returns (Acl);

// Get a data record.
rpc GetData(GetDataRequest) returns (Data) {
option (google.api.http).get = \"/v2/{resource=**}\";
}
}

Example of a mixin configuration:

apis:
- name: google.storage.v2.Storage
mixins:
- name: google.acl.v1.AccessControl

The mixin construct implies that all methods in `AccessControl` are
also declared with same name and request/response types in
`Storage`. A documentation generator or annotation processor will
see the effective `Storage.GetAcl` method after inheriting
documentation and annotations as follows:

service Storage {
// Get the underlying ACL object.
rpc GetAcl(GetAclRequest) returns (Acl) {
option (google.api.http).get = \"/v2/{resource=**}:getAcl\";
}
...
}

Note how the version in the path pattern changed from `v1` to `v2`.

If the `root` field in the mixin is specified, it should be a
relative path under which inherited HTTP paths are placed. Example:

apis:
- name: google.storage.v2.Storage
mixins:
- name: google.acl.v1.AccessControl
root: acls

This implies the following inherited HTTP annotation:

service Storage {
// Get the underlying ACL object.
rpc GetAcl(GetAclRequest) returns (Acl) {
option (google.api.http).get = \"/v2/acls/{resource=**}:getAcl\";
}
...
}"))

(defclass google.protobuf:duration (protocol-beta:message)
  ((google.protobuf:seconds :accessor google.protobuf:seconds :initarg :seconds
    :number 1 :field-type :int64 :presence :implicit
    :documentation "Signed seconds of the span of time. Must be from -315,576,000,000
to +315,576,000,000 inclusive. Note: these bounds are computed from:
60 sec/min * 60 min/hr * 24 hr/day * 365.25 days/year * 10000 years")
   (google.protobuf:nanos :accessor google.protobuf:nanos :initarg :nanos
    :number 2 :field-type :int32 :presence :implicit
    :documentation "Signed fractions of a second at nanosecond resolution of the span
of time. Durations less than one second are represented with a 0
`seconds` field and a positive or negative `nanos` field. For durations
of one second or more, a non-zero value for the `nanos` field must be
of the same sign as the `seconds` field. Must be from -999,999,999
to +999,999,999 inclusive."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Duration")
  (:documentation "A Duration represents a signed, fixed-length span of time represented
as a count of seconds and fractions of seconds at nanosecond
resolution. It is independent of any calendar and concepts like \"day\"
or \"month\". It is related to Timestamp in that the difference between
two Timestamp values is a Duration and it can be added or subtracted
from a Timestamp. Range is approximately +-10,000 years.

# Examples

Example 1: Compute Duration from two Timestamps in pseudo code.

Timestamp start = ...;
Timestamp end = ...;
Duration duration = ...;

duration.seconds = end.seconds - start.seconds;
duration.nanos = end.nanos - start.nanos;

if (duration.seconds < 0 && duration.nanos > 0) {
duration.seconds += 1;
duration.nanos -= 1000000000;
} else if (duration.seconds > 0 && duration.nanos < 0) {
duration.seconds -= 1;
duration.nanos += 1000000000;
}

Example 2: Compute Timestamp from Timestamp + Duration in pseudo code.

Timestamp start = ...;
Duration duration = ...;
Timestamp end = ...;

end.seconds = start.seconds + duration.seconds;
end.nanos = start.nanos + duration.nanos;

if (end.nanos < 0) {
end.seconds -= 1;
end.nanos += 1000000000;
} else if (end.nanos >= 1000000000) {
end.seconds += 1;
end.nanos -= 1000000000;
}

Example 3: Compute Duration from datetime.timedelta in Python.

td = datetime.timedelta(days=3, minutes=10)
duration = Duration()
duration.FromTimedelta(td)

# JSON Mapping

In JSON format, the Duration type is encoded as a string rather than an
object, where the string ends in the suffix \"s\" (indicating seconds) and
is preceded by the number of seconds, with nanoseconds expressed as
fractional seconds. For example, 3 seconds with 0 nanoseconds should be
encoded in JSON format as \"3s\", while 3 seconds and 1 nanosecond should
be expressed in JSON format as \"3.000000001s\", and 3 seconds and 1
microsecond should be expressed in JSON format as \"3.000001s\"."))

(defclass google.protobuf:empty (protocol-beta:message)
  ()
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Empty")
  (:documentation "A generic empty message that you can re-use to avoid defining duplicated
empty messages in your APIs. A typical example is to use it as the request
or the response type of an API method. For instance:

service Foo {
rpc Bar(google.protobuf.Empty) returns (google.protobuf.Empty);
}"))

(defclass google.protobuf:field-mask (protocol-beta:message)
  ((google.protobuf:paths :accessor google.protobuf:paths :initarg :paths
    :number 1 :field-type :string :label :repeated
    :documentation "The set of field mask paths."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.FieldMask")
  (:documentation "`FieldMask` represents a set of symbolic field paths, for example:

paths: \"f.a\"
paths: \"f.b.d\"

Here `f` represents a field in some root message, `a` and `b`
fields in the message found in `f`, and `d` a field found in the
message in `f.b`.

Field masks are used to specify a subset of fields that should be
returned by a get operation or modified by an update operation.
Field masks also have a custom JSON encoding (see below).

# Field Masks in Projections

When used in the context of a projection, a response message or
sub-message is filtered by the API to only contain those fields as
specified in the mask. For example, if the mask in the previous
example is applied to a response message as follows:

f {
a : 22
b {
d : 1
x : 2
}
y : 13
}
z: 8

The result will not contain specific values for fields x,y and z
(their value will be set to the default, and omitted in proto text
output):


f {
a : 22
b {
d : 1
}
}

A repeated field is not allowed except at the last position of a
paths string.

If a FieldMask object is not present in a get operation, the
operation applies to all fields (as if a FieldMask of all fields
had been specified).

Note that a field mask does not necessarily apply to the
top-level response message. In case of a REST get operation, the
field mask applies directly to the response, but in case of a REST
list operation, the mask instead applies to each individual message
in the returned resource list. In case of a REST custom method,
other definitions may be used. Where the mask applies will be
clearly documented together with its declaration in the API.  In
any case, the effect on the returned resource/resources is required
behavior for APIs.

# Field Masks in Update Operations

A field mask in update operations specifies which fields of the
targeted resource are going to be updated. The API is required
to only change the values of the fields as specified in the mask
and leave the others untouched. If a resource is passed in to
describe the updated values, the API ignores the values of all
fields not covered by the mask.

If a repeated field is specified for an update operation, new values will
be appended to the existing repeated field in the target resource. Note that
a repeated field is only allowed in the last position of a `paths` string.

If a sub-message is specified in the last position of the field mask for an
update operation, then new value will be merged into the existing sub-message
in the target resource.

For example, given the target message:

f {
b {
d: 1
x: 2
}
c: [1]
}

And an update message:

f {
b {
d: 10
}
c: [2]
}

then if the field mask is:

paths: [\"f.b\", \"f.c\"]

then the result will be:

f {
b {
d: 10
x: 2
}
c: [1, 2]
}

An implementation may provide options to override this default behavior for
repeated and message fields.

Note that libraries which implement FieldMask resolution have various
different behaviors in the face of empty masks or the special \"*\" mask.
When implementing a service you should confirm these cases have the
appropriate behavior in the underlying FieldMask library that you desire,
and you may need to special case those cases in your application code if
the underlying field mask library behavior differs from your intended
service semantics.

Update methods implementing https://google.aip.dev/134
- MUST support the special value * meaning \"full replace\"
- MUST treat an omitted field mask as \"replace fields which are present\".

Other methods implementing https://google.aip.dev/157
- SHOULD support the special value \"*\" to mean \"get all\".
- MUST treat an omitted field mask to mean \"get all\", unless otherwise
documented.

## Considerations for HTTP REST

The HTTP kind of an update operation which uses a field mask must
be set to PATCH instead of PUT in order to satisfy HTTP semantics
(PUT must only be used for full updates).

# JSON Encoding of Field Masks

In JSON, a field mask is encoded as a single string where paths are
separated by a comma. Fields name in each path are converted
to/from lower-camel naming conventions.

As an example, consider the following message declarations:

message Profile {
User user = 1;
Photo photo = 2;
}
message User {
string display_name = 1;
string address = 2;
}

In proto a field mask for `Profile` may look as such:

mask {
paths: \"user.display_name\"
paths: \"photo\"
}

In JSON, the same mask is represented as below:

{
mask: \"user.displayName,photo\"
}

# Field Masks and Oneof Fields

Field masks treat fields in oneofs just as regular fields. Consider the
following message:

message SampleMessage {
oneof test_oneof {
string name = 4;
SubMessage sub_message = 9;
}
}

The field mask can be:

mask {
paths: \"name\"
}

Or:

mask {
paths: \"sub_message\"
}

Note that oneof type names (\"test_oneof\" in this case) cannot be used in
paths.

## Field Mask Verification

The implementation of any API method which has a FieldMask type field in the
request should verify the included field paths, and return an
`INVALID_ARGUMENT` error if any path is unmappable."))

(defclass google.protobuf:struct (protocol-beta:message)
  ((google.protobuf:fields :accessor google.protobuf:fields :initarg :fields
    :number 1 :field-type (:map :string google.protobuf:value)
    :documentation "Unordered map of dynamically typed values."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Struct")
  (:documentation "Represents a JSON object.

An unordered key-value map, intending to perfectly capture the semantics of a
JSON object. This enables parsing any arbitrary JSON payload as a message
field in ProtoJSON format.

This follows RFC 8259 guidelines for interoperable JSON: notably this type
cannot represent large Int64 values or `NaN`/`Infinity` numbers,
since the JSON format generally does not support those values in its number
type.

If you do not intend to parse arbitrary JSON into your message, a custom
typed message should be preferred instead of using this type."))

(defclass google.protobuf:value (protocol-beta:message)
  ((google.protobuf:null-value :accessor google.protobuf:null-value :initarg :null-value
    :number 1 :field-type google.protobuf:null-value :oneof google.protobuf:kind
    :documentation "Represents a JSON `null`.")
   (google.protobuf:number-value :accessor google.protobuf:number-value :initarg :number-value
    :number 2 :field-type :double :oneof google.protobuf:kind
    :documentation "Represents a JSON number. Must not be `NaN`, `Infinity` or
`-Infinity`, since those are not supported in JSON. This also cannot
represent large Int64 values, since JSON format generally does not
support them in its number type.")
   (google.protobuf:string-value :accessor google.protobuf:string-value :initarg :string-value
    :number 3 :field-type :string :oneof google.protobuf:kind
    :documentation "Represents a JSON string.")
   (google.protobuf:bool-value :accessor google.protobuf:bool-value :initarg :bool-value
    :number 4 :field-type :bool :oneof google.protobuf:kind
    :documentation "Represents a JSON boolean (`true` or `false` literal in JSON).")
   (google.protobuf:struct-value :accessor google.protobuf:struct-value :initarg :struct-value
    :number 5 :field-type google.protobuf:struct :oneof google.protobuf:kind
    :documentation "Represents a JSON object.")
   (google.protobuf:list-value :accessor google.protobuf:list-value :initarg :list-value
    :number 6 :field-type google.protobuf:list-value :oneof google.protobuf:kind
    :documentation "Represents a JSON array."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Value")
  (:documentation "Represents a JSON value.

`Value` represents a dynamically typed value which can be either
null, a number, a string, a boolean, a recursive struct value, or a
list of values. A producer of value is expected to set one of these
variants. Absence of any variant is an invalid state."))

(defclass google.protobuf:list-value (protocol-beta:message)
  ((google.protobuf:values :accessor google.protobuf:values :initarg :values
    :number 1 :field-type google.protobuf:value :label :repeated
    :documentation "Repeated field of dynamically typed values."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.ListValue")
  (:documentation "Represents a JSON array."))

(defclass google.protobuf:timestamp (protocol-beta:message)
  ((google.protobuf:seconds :accessor google.protobuf:seconds :initarg :seconds
    :number 1 :field-type :int64 :presence :implicit
    :documentation "Represents seconds of UTC time since Unix epoch 1970-01-01T00:00:00Z. Must
be between -62135596800 and 253402300799 inclusive (which corresponds to
0001-01-01T00:00:00Z to 9999-12-31T23:59:59Z).")
   (google.protobuf:nanos :accessor google.protobuf:nanos :initarg :nanos
    :number 2 :field-type :int32 :presence :implicit
    :documentation "Non-negative fractions of a second at nanosecond resolution. This field is
the nanosecond portion of the duration, not an alternative to seconds.
Negative second values with fractions must still have non-negative nanos
values that count forward in time. Must be between 0 and 999,999,999
inclusive."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Timestamp")
  (:documentation "A Timestamp represents a point in time independent of any time zone or local
calendar, encoded as a count of seconds and fractions of seconds at
nanosecond resolution. The count is relative to an epoch at UTC midnight on
January 1, 1970, in the proleptic Gregorian calendar which extends the
Gregorian calendar backwards to year one.

All minutes are 60 seconds long. Leap seconds are \"smeared\" so that no leap
second table is needed for interpretation, using a [24-hour linear
smear](https://developers.google.com/time/smear).

The range is from 0001-01-01T00:00:00Z to 9999-12-31T23:59:59.999999999Z. By
restricting to that range, we ensure that we can convert to and from [RFC
3339](https://www.ietf.org/rfc/rfc3339.txt) date strings.

# Examples

Example 1: Compute Timestamp from POSIX `time()`.

Timestamp timestamp;
timestamp.set_seconds(time(NULL));
timestamp.set_nanos(0);

Example 2: Compute Timestamp from POSIX `gettimeofday()`.

struct timeval tv;
gettimeofday(&tv, NULL);

Timestamp timestamp;
timestamp.set_seconds(tv.tv_sec);
timestamp.set_nanos(tv.tv_usec * 1000);

Example 3: Compute Timestamp from Win32 `GetSystemTimeAsFileTime()`.

FILETIME ft;
GetSystemTimeAsFileTime(&ft);
UINT64 ticks = (((UINT64)ft.dwHighDateTime) << 32) | ft.dwLowDateTime;

// A Windows tick is 100 nanoseconds. Windows epoch 1601-01-01T00:00:00Z
// is 11644473600 seconds before Unix epoch 1970-01-01T00:00:00Z.
Timestamp timestamp;
timestamp.set_seconds((INT64) ((ticks / 10000000) - 11644473600LL));
timestamp.set_nanos((INT32) ((ticks % 10000000) * 100));

Example 4: Compute Timestamp from Java `System.currentTimeMillis()`.

long millis = System.currentTimeMillis();

Timestamp timestamp = Timestamp.newBuilder().setSeconds(millis / 1000)
.setNanos((int) ((millis % 1000) * 1000000)).build();

Example 5: Compute Timestamp from Java `Instant.now()`.

Instant now = Instant.now();

Timestamp timestamp =
Timestamp.newBuilder().setSeconds(now.getEpochSecond())
.setNanos(now.getNano()).build();

Example 6: Compute Timestamp from current time in Python.

timestamp = Timestamp()
timestamp.GetCurrentTime()

# JSON Mapping

In JSON format, the Timestamp type is encoded as a string in the
[RFC 3339](https://www.ietf.org/rfc/rfc3339.txt) format. That is, the
format is \"{year}-{month}-{day}T{hour}:{min}:{sec}[.{frac_sec}]Z\"
where {year} is always expressed using four digits while {month}, {day},
{hour}, {min}, and {sec} are zero-padded to two digits each. The fractional
seconds, which can go up to 9 digits (i.e. up to 1 nanosecond resolution),
are optional. The \"Z\" suffix indicates the timezone (\"UTC\"); the timezone
is required. A ProtoJSON serializer should always use UTC (as indicated by
\"Z\") when printing the Timestamp type and a ProtoJSON parser should be
able to accept both UTC and other timezones (as indicated by an offset).

For example, \"2017-01-15T01:30:15.01Z\" encodes 15.01 seconds past
01:30 UTC on January 15, 2017.

In JavaScript, one can convert a Date object to this format using the
standard
[toISOString()](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Date/toISOString)
method. In Python, a standard `datetime.datetime` object can be converted
to this format using
[`strftime`](https://docs.python.org/2/library/time.html#time.strftime) with
the time format spec '%Y-%m-%dT%H:%M:%S.%fZ'. Likewise, in Java, one can use
the Joda Time's [`ISODateTimeFormat.dateTime()`](
http://joda-time.sourceforge.net/apidocs/org/joda/time/format/ISODateTimeFormat.html#dateTime()
) to obtain a formatter capable of generating timestamps in this format."))

(defclass google.protobuf:double-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :double :presence :implicit
    :documentation "The double value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.DoubleValue")
  (:documentation "Wrapper message for `double`.

The JSON representation for `DoubleValue` is JSON number.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:float-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :float :presence :implicit
    :documentation "The float value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.FloatValue")
  (:documentation "Wrapper message for `float`.

The JSON representation for `FloatValue` is JSON number.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:int64-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :int64 :presence :implicit
    :documentation "The int64 value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Int64Value")
  (:documentation "Wrapper message for `int64`.

The JSON representation for `Int64Value` is JSON string.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:u-int64-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :uint64 :presence :implicit
    :documentation "The uint64 value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.UInt64Value")
  (:documentation "Wrapper message for `uint64`.

The JSON representation for `UInt64Value` is JSON string.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:int32-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :int32 :presence :implicit
    :documentation "The int32 value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.Int32Value")
  (:documentation "Wrapper message for `int32`.

The JSON representation for `Int32Value` is JSON number.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:u-int32-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :uint32 :presence :implicit
    :documentation "The uint32 value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.UInt32Value")
  (:documentation "Wrapper message for `uint32`.

The JSON representation for `UInt32Value` is JSON number.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:bool-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :bool :presence :implicit
    :documentation "The bool value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.BoolValue")
  (:documentation "Wrapper message for `bool`.

The JSON representation for `BoolValue` is JSON `true` and `false`.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:string-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :string :presence :implicit
    :documentation "The string value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.StringValue")
  (:documentation "Wrapper message for `string`.

The JSON representation for `StringValue` is JSON string.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))

(defclass google.protobuf:bytes-value (protocol-beta:message)
  ((google.protobuf:value :accessor google.protobuf:value :initarg :value
    :number 1 :field-type :bytes :presence :implicit
    :documentation "The bytes value."))
  (:metaclass protocol-beta:message-class)
  (:schema-name "google.protobuf.BytesValue")
  (:documentation "Wrapper message for `bytes`.

The JSON representation for `BytesValue` is JSON string.

Not recommended for use in new APIs, but still useful for legacy APIs and
has no plan to be removed."))
