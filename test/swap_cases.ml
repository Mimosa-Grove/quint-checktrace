(* Integration cells for the type-blind library boundary: the narrowed class-10
   position, class 12 on non-canonical standalone integer text, and the
   structural-refusal rows of the exact three-key object. The CLI cells
   exercise the same movements through the shipped binary. Licence:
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
        (Printf.sprintf "%s: refused at class %d: %s" label
           refusal.Decoder.klass refusal.Decoder.message)

let test_narrowed_variant_position () =
  check_class "taxonomy: malformed variant position"
    [ ("v", Ir_types.Str) ]
    "{\"tag\":true,\"value\":true}" 13

let test_non_canonical_int_text () =
  check_class "taxonomy: non-canonical int text"
    [ ("v", Ir_types.Int) ]
    "{\"#bigint\":\"007\"}" 12

let malformed_shape =
  "{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"0\"},\"c\":[{\"#tup\":[]}]}"

let test_structural_refusal_rows () =
  check_class "taxonomy: structural refusal at int"
    [ ("v", Ir_types.Int) ]
    malformed_shape 12;
  check_class "taxonomy: structural refusal at str"
    [ ("v", Ir_types.Str) ]
    malformed_shape 13;
  check_class "taxonomy: structural refusal at record that rejects"
    [
      ( "v",
        Ir_types.Record
          [
            ("s", Ir_types.Str);
            ("e", Ir_types.Int);
            ("c", Ir_types.List (Ir_types.Tuple []));
          ] );
    ]
    malformed_shape 13;
  check_class "taxonomy: structural refusal at record that accepts"
    [
      ( "v",
        Ir_types.Record
          [
            ("s", Ir_types.Int);
            ("e", Ir_types.Int);
            ("c", Ir_types.List (Ir_types.Tuple []));
          ] );
    ]
    malformed_shape 0

let test_legal_record_accepted () =
  check_accepted "taxonomy: legal record value"
    [ ("v", Ir_types.Record [ ("a", Ir_types.Int); ("b", Ir_types.Str) ]) ]
    "{\"a\":{\"#bigint\":\"1\"},\"b\":\"x\"}"

(* The shipped CLI must report the same classes as the library API at the same
   positions: the structural phase carries the declared types the typed pass
   resolves. *)

let run_cli args =
  Proc.run_combined ~timeout:90.0
    (Array.of_list (Evaluator_cases.binary () :: args))

let write_file path text =
  let channel = open_out path in
  output_string channel text;
  close_out channel

let check_cli_refusal label ?expected_class args =
  let capture = run_cli args in
  Alcotest.(check bool) (label ^ ": exits 2") true (capture.Proc.status = Some 2);
  Alcotest.(check bool)
    (label ^ ": stage decode") true
    (Evaluator_cases.stage_named "decode" capture.Proc.output);
  match expected_class with
  | Some klass ->
      Alcotest.(check bool)
        (Printf.sprintf "%s: class %d" label klass)
        true
        (Corpus_support.contains_sub capture.Proc.output
           (Printf.sprintf "class %d" klass))
  | None ->
      Alcotest.(check bool)
        (label ^ ": class-free") false
        (Corpus_support.contains_sub capture.Proc.output "class")

let plain_trace value =
  "{\"vars\":[\"count\",\"log\"],\"states\":"
  ^ Printf.sprintf "[{\"#meta\":{\"index\":0},\"count\":%s,\"log\":[]}]}" value

let plain_spec () =
  Filename.concat (Corpus_support.fixtures_dir ()) "plain-pass.qnt"

let plain_args =
  [ "--main=Plain"; "--invariant=nonNegative"; "--invariant=logLengthMatches" ]

let test_cli_non_canonical_int () =
  let trace =
    Filename.concat (Evaluator_cases.temp_dir ()) "noncanonical.itf.json"
  in
  write_file trace (plain_trace "{\"#bigint\":\"007\"}");
  check_cli_refusal "cli: non-canonical integer text at int" ~expected_class:12
    ([ plain_spec (); trace ] @ plain_args)

let test_cli_structural_int () =
  let trace =
    Filename.concat (Evaluator_cases.temp_dir ()) "structural.itf.json"
  in
  write_file trace (plain_trace malformed_shape);
  check_cli_refusal "cli: structural refusal at int" ~expected_class:12
    ([ plain_spec (); trace ] @ plain_args)

let test_cli_record_accepts () =
  let directory = Evaluator_cases.temp_dir () in
  let spec = Filename.concat directory "rec-accepts.qnt" in
  write_file spec
    ("module RecAccept {\n  var r: { s: int, e: int, c: List[()] }\n\n"
   ^ "  val ok = r.e >= 0\n}\n");
  let trace = Filename.concat directory "rec-accepts.itf.json" in
  write_file trace
    (Printf.sprintf
       "{\"vars\":[\"r\"],\"states\":[{\"#meta\":{\"index\":0},\"r\":%s}]}"
       malformed_shape);
  check_cli_refusal "cli: structural refusal class-free at an accepting record"
    [ spec; trace; "--main=RecAccept"; "--invariant=ok" ]

let check_cli_accepts label args =
  let capture = run_cli args in
  Alcotest.(check bool) (label ^ ": exits 0") true (capture.Proc.status = Some 0)

let check_cli_refusal_at label ~expected_class ~path args =
  let capture = run_cli args in
  Alcotest.(check bool) (label ^ ": exits 2") true (capture.Proc.status = Some 2);
  Alcotest.(check bool)
    (label ^ ": stage decode") true
    (Evaluator_cases.stage_named "decode" capture.Proc.output);
  Alcotest.(check bool)
    (Printf.sprintf "%s: class %d" label expected_class)
    true
    (Corpus_support.contains_sub capture.Proc.output
       (Printf.sprintf "class %d" expected_class));
  Alcotest.(check bool)
    (label ^ ": path " ^ path)
    true
    (Corpus_support.contains_sub capture.Proc.output path)

let list_int_spec () =
  Filename.concat (Corpus_support.fixtures_dir ()) "class13-list-element.qnt"

let list_args = [ "--main=ListInt"; "--invariant=ok" ]

let list_trace value =
  Printf.sprintf
    "{\"vars\":[\"l\"],\"states\":[{\"#meta\":{\"index\":0},\"l\":%s}]}" value

let test_cli_nested_non_canonical_int () =
  let trace =
    Filename.concat
      (Evaluator_cases.temp_dir ())
      "listint-noncanonical.itf.json"
  in
  write_file trace (list_trace "[{\"#bigint\":\"007\"}]");
  check_cli_refusal_at "cli: nested non-canonical integer text"
    ~expected_class:12 ~path:"states/0/l/0"
    ([ list_int_spec (); trace ] @ list_args)

let test_cli_nested_structural_int () =
  let trace =
    Filename.concat (Evaluator_cases.temp_dir ()) "listint-structural.itf.json"
  in
  write_file trace (list_trace ("[" ^ malformed_shape ^ "]"));
  check_cli_refusal_at "cli: nested structural refusal at int"
    ~expected_class:12 ~path:"states/0/l/0"
    ([ list_int_spec (); trace ] @ list_args)

let test_cli_nested_null_shape () =
  let trace =
    Filename.concat (Evaluator_cases.temp_dir ()) "listint-nullshape.itf.json"
  in
  write_file trace
    (list_trace "[{\"s\":null,\"e\":{\"#bigint\":\"0\"},\"c\":[]}]");
  check_cli_refusal_at "cli: nested null inside the integer shape"
    ~expected_class:12 ~path:"states/0/l/0"
    ([ list_int_spec (); trace ] @ list_args)

let test_cli_nested_accepted () =
  let trace =
    Filename.concat (Evaluator_cases.temp_dir ()) "listint-accepted.itf.json"
  in
  write_file trace (list_trace "[{\"#bigint\":\"1\"},{\"#bigint\":\"2\"}]");
  check_cli_accepts "cli: nested well-formed list accepted"
    ([ list_int_spec (); trace ] @ list_args)

let suite =
  [
    Alcotest.test_case "malformed variant position" `Quick
      test_narrowed_variant_position;
    Alcotest.test_case "non-canonical int text" `Quick
      test_non_canonical_int_text;
    Alcotest.test_case "structural refusal rows" `Quick
      test_structural_refusal_rows;
    Alcotest.test_case "legal record accepted" `Quick test_legal_record_accepted;
    Alcotest.test_case "CLI non-canonical int text" `Quick
      test_cli_non_canonical_int;
    Alcotest.test_case "CLI structural refusal at int" `Quick
      test_cli_structural_int;
    Alcotest.test_case "CLI class-free record refusal" `Quick
      test_cli_record_accepts;
    Alcotest.test_case "CLI nested non-canonical int text" `Quick
      test_cli_nested_non_canonical_int;
    Alcotest.test_case "CLI nested structural refusal at int" `Quick
      test_cli_nested_structural_int;
    Alcotest.test_case "CLI nested null inside the shape" `Quick
      test_cli_nested_null_shape;
    Alcotest.test_case "CLI nested well-formed list accepted" `Quick
      test_cli_nested_accepted;
  ]
