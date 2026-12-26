;;; Schemas that protoc refuses and the library accepts, each a list of lines.
;;; docs/schemas.md says why; t/tools/compare-with-protoc.lisp checks that protoc
;;; still refuses them.
(
;; Generated code in other languages
("message A { optional int32 a = 1 [jstype = JS_STRING]; }")
("option java_generic_services = true; option optimize_for = LITE_RUNTIME; service S { }")
;; The declaration and verification options of extension ranges
("message A { extensions 4 [declaration = { number: 4 full_name: '.b' type: 'int32' }]; } extend A { optional string c = 4; }")
;; A required field left out of an option's value
("import 'google/protobuf/descriptor.proto'; message M { required int32 r = 1; } extend google.protobuf.FileOptions { optional M x = 50000; } option (x) = { };")
;; Naming style and visibility
("edition = '2024'; message lower_case { int32 a = 1; }")
)
