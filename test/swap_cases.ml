(* Integration cells for the type-blind library boundary: the narrowed class-10
   position, class 12 on non-canonical standalone integer text, and the
   structural-refusal rows of the exact three-key object. Licence:
   AGPL-3.0-or-later; see README.md. *)

let trace value =
  Printf.sprintf
    "{\"vars\":[\"v\"],\"states\":[{\"#meta\":{\"index\":0},\"v\":%s}]}" value

let decode decls value = Decoder.decode ~decls (trace value)

let check_class label decls value expected =
  match decode decls value with
  | Ok _ ->
      Alcotest.fail
        (Printf.sprintf "%s: decoded successfully, expected class %d" label
           expected)
  | Error refusal ->
      Alcotest.(check int) (label ^ ": class") expected refusal.Decoder.klass;
      Alcotest.(check string) (label ^ ": stage") "decode" refusal.Decoder.stage

let check_accepted label decls value =
  match decode decls value with
  | Ok _ -> ()
  | Error refusal ->
      Alcotest.fail
        (Printf.sprintf "%s: refused at class %d: %s" label refusal.Decoder.klass
           refusal.Decoder.message)

let test_narrowed_variant_position () =
  check_class "taxonomy: malformed variant position"
    [ ("v", Ir_types.Str) ]
    "{\"tag\":true,\"value\":true}" 13

let test_non_canonical_int_text () =
  check_class "taxonomy: non-canonical int text" [ ("v", Ir_types.Int) ]
    "{\"#bigint\":\"007\"}" 12

let malformed_shape = "{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"0\"},\"c\":[{\"#tup\":[]}]}"

let test_structural_refusal_rows () =
  check_class "taxonomy: structural refusal at int" [ ("v", Ir_types.Int) ]
    malformed_shape 12;
  check_class "taxonomy: structural refusal at str" [ ("v", Ir_types.Str) ]
    malformed_shape 13;
  check_class "taxonomy: structural refusal at record that rejects"
    [ ("v", Ir_types.Record [ ("s", Ir_types.Str); ("e", Ir_types.Int); ("c", Ir_types.List (Ir_types.Tuple [])) ]) ]
    malformed_shape 13;
  check_class "taxonomy: structural refusal at record that accepts"
    [ ("v", Ir_types.Record [ ("s", Ir_types.Int); ("e", Ir_types.Int); ("c", Ir_types.List (Ir_types.Tuple [])) ]) ]
    malformed_shape 0

let test_legal_record_accepted () =
  check_accepted "taxonomy: legal record value"
    [ ("v", Ir_types.Record [ ("a", Ir_types.Int); ("b", Ir_types.Str) ]) ]
    "{\"a\":{\"#bigint\":\"1\"},\"b\":\"x\"}"

let suite =
  [
    Alcotest.test_case "malformed variant position" `Quick
      test_narrowed_variant_position;
    Alcotest.test_case "non-canonical int text" `Quick
      test_non_canonical_int_text;
    Alcotest.test_case "structural refusal rows" `Quick
      test_structural_refusal_rows;
    Alcotest.test_case "legal record accepted" `Quick
      test_legal_record_accepted;
  ]
