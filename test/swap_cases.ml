(* Integration cells for the typed pass over the anchor JSON: the class-10
   malformed-variant position, class 12 on non-canonical standalone integer
   text, the record-position acceptances, and the probe table's ruled verdicts.
   The CLI cells exercise the same movements through the shipped binary.
   Licence: AGPL-3.0-or-later; see README.md. *)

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
    "{\"tag\":true,\"value\":true}" 10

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
  check_accepted "taxonomy: structural refusal at record that accepts"
    [
      ( "v",
        Ir_types.Record
          [
            ("s", Ir_types.Int);
            ("e", Ir_types.Int);
            ("c", Ir_types.List (Ir_types.Tuple []));
          ] );
    ]
    malformed_shape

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

let check_cli_accepts label args =
  let capture = run_cli args in
  Alcotest.(check bool) (label ^ ": exits 0") true (capture.Proc.status = Some 0)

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
  check_cli_accepts "cli: structural refusal class-free at an accepting record"
    [ spec; trace; "--main=RecAccept"; "--invariant=ok" ]

(* The library's value model refuses the record field sets its own reader
   branch claims. The declared type accepted the value, so the request must
   still carry it: the encoder renders those rows itself. Both forms reach the
   evaluator and return a verdict, never a fatal exception. *)
let test_cli_library_refused_record_forms () =
  let directory = Evaluator_cases.temp_dir () in
  let spec = Filename.concat directory "tag-rec.qnt" in
  write_file spec
    ("module TagRec {\n  var r: { tag: str }\n\n"
   ^ "  val ok = r.tag == \"hello\"\n}\n");
  let trace = Filename.concat directory "tag-rec.itf.json" in
  write_file trace
    "{\"vars\":[\"r\"],\"states\":[{\"#meta\":{\"index\":0},\"r\":{\"tag\":\"hello\"}}]}";
  check_cli_accepts "cli: one-key tag record reaches the evaluator"
    [ spec; trace; "--main=TagRec"; "--invariant=ok" ];
  let spec = Filename.concat directory "tag-bool.qnt" in
  write_file spec
    ("module TagBool {\n  var r: { tag: bool }\n\n"
   ^ "  val ok = r.tag == true\n}\n");
  let trace = Filename.concat directory "tag-bool.itf.json" in
  write_file trace
    "{\"vars\":[\"r\"],\"states\":[{\"#meta\":{\"index\":0},\"r\":{\"tag\":true}}]}";
  check_cli_accepts "cli: one-key non-STRING tag record reaches the evaluator"
    [ spec; trace; "--main=TagBool"; "--invariant=ok" ];
  let spec = Filename.concat directory "tag-bool-fail.qnt" in
  write_file spec
    ("module TagBoolFail {\n  var r: { tag: bool }\n\n"
   ^ "  val bad = not(r.tag)\n}\n");
  let capture =
    run_cli [ spec; trace; "--main=TagBoolFail"; "--invariant=bad" ]
  in
  Alcotest.(check bool)
    "cli: one-key non-STRING tag record FAILs" true
    (capture.Proc.status = Some 1);
  Alcotest.(check bool)
    "cli: the record renders its field set" true
    (Corpus_support.contains_sub capture.Proc.output "{ tag: true }");
  let spec = Filename.concat directory "sec-two.qnt" in
  write_file spec
    ("module SecTwo {\n  var r: { e: int, s: int, c: List[()] }\n\n"
   ^ "  val ok = r.s == 1\n}\n");
  let trace = Filename.concat directory "sec-two.itf.json" in
  write_file trace
    ("{\"vars\":[\"r\"],\"states\":[{\"#meta\":{\"index\":0},"
   ^ "\"r\":{\"e\":{\"#bigint\":\"0\"},\"s\":{\"#bigint\":\"1\"},"
   ^ "\"c\":[{\"#tup\":[]}]}}]}");
  check_cli_accepts "cli: non-shape-order integer record reaches the evaluator"
    [ spec; trace; "--main=SecTwo"; "--invariant=ok" ]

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

(* The probe table's ruled verdicts. The declared type governs at every typed
   position, the integer text follows the library's canonical rule, the
   metadata integers are bare JSON integer lexemes, and the class-free
   structural refusal is suppressed at a record position whose fields accept
   the value. *)

type verdict = Accept | Refuse of int * string list

let check_probe label decls raw verdict =
  match (Decoder.decode ~decls raw, verdict) with
  | Ok _, Accept -> ()
  | Ok _, Refuse (klass, _) ->
      Alcotest.fail
        (Printf.sprintf "%s: decoded successfully, expected class %d" label
           klass)
  | Error refusal, Accept ->
      Alcotest.fail
        (Printf.sprintf "%s: refused at class %d: %s" label
           refusal.Decoder.klass refusal.Decoder.message)
  | Error refusal, Refuse (klass, tokens) ->
      Alcotest.(check int) (label ^ ": class") klass refusal.Decoder.klass;
      Alcotest.(check string) (label ^ ": stage") "decode" refusal.Decoder.stage;
      List.iter
        (fun token ->
          Alcotest.(check bool)
            (label ^ ": token " ^ token)
            true
            (Corpus_support.contains_sub refusal.Decoder.message token))
        tokens

let sec_unit =
  [
    ("s", Ir_types.Int);
    ("e", Ir_types.Int);
    ("c", Ir_types.List (Ir_types.Tuple []));
  ]

let probe_rows =
  [
    ( "probe c02 malformed shape at an accepting record",
      [ ("v", Ir_types.Record sec_unit) ],
      trace malformed_shape,
      Accept );
    ( "probe c38 malformed shape nested in an accepting record",
      [ ("v", Ir_types.Record [ ("r", Ir_types.Record sec_unit) ]) ],
      trace (Printf.sprintf "{\"r\":%s}" malformed_shape),
      Accept );
    ( "probe c45 one-key tag record",
      [ ("v", Ir_types.Record [ ("tag", Ir_types.Str) ]) ],
      trace "{\"tag\":\"hello\"}",
      Accept );
    ( "probe c49 one-key tag at a str position",
      [ ("v", Ir_types.Str) ],
      trace "{\"tag\":\"hello\"}",
      Refuse (13, [ "cannot be typed" ]) );
    ( "probe c46 one-key UNIT at a record",
      [ ("v", Ir_types.Record [ ("tag", Ir_types.Str) ]) ],
      trace "{\"tag\":\"UNIT\"}",
      Refuse (16, [ "collision" ]) );
    ( "probe f01 malformed shape at a set element",
      [ ("v", Ir_types.Set (Ir_types.Record sec_unit)) ],
      trace (Printf.sprintf "{\"#set\":[%s]}" malformed_shape),
      Accept );
    ( "probe f02 malformed shape at a tuple slot",
      [ ("v", Ir_types.Tuple [ Ir_types.Record sec_unit ]) ],
      trace (Printf.sprintf "{\"#tup\":[%s]}" malformed_shape),
      Accept );
    ( "probe f03 malformed shape at a map key",
      [ ("v", Ir_types.Map (Ir_types.Record sec_unit, Ir_types.Int)) ],
      trace
        (Printf.sprintf "{\"#map\":[[%s,{\"#bigint\":\"1\"}]]}" malformed_shape),
      Accept );
    ( "probe f08 one-key tag at a set element record",
      [ ("v", Ir_types.Set (Ir_types.Record [ ("tag", Ir_types.Str) ])) ],
      trace "{\"#set\":[{\"tag\":\"hello\"}]}",
      Accept );
    ( "probe f04 malformed shape at a set element of int",
      [ ("v", Ir_types.Set Ir_types.Int) ],
      trace (Printf.sprintf "{\"#set\":[%s]}" malformed_shape),
      Refuse (12, [ "malformed member" ]) );
    ( "probe f06 null inside the shape at a set element of int",
      [ ("v", Ir_types.Set Ir_types.Int) ],
      trace
        "{\"#set\":[{\"s\":null,\"e\":{\"#bigint\":\"0\"},\"c\":[{\"#tup\":[]}]}]}",
      Refuse (12, [ "null value inside the integer shape" ]) );
    ( "probe e03 record field non-canonical int",
      [ ("v", Ir_types.Record [ ("n", Ir_types.Int) ]) ],
      trace "{\"n\":{\"#bigint\":\"007\"}}",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/n" ]) );
    ( "probe e04 tuple slot non-canonical int",
      [ ("v", Ir_types.Tuple [ Ir_types.Int; Ir_types.Str ]) ],
      trace "{\"#tup\":[{\"#bigint\":\"007\"},\"x\"]}",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/0" ]) );
    ( "probe e05 set element non-canonical int",
      [ ("v", Ir_types.Set Ir_types.Int) ],
      trace "{\"#set\":[{\"#bigint\":\"007\"}]}",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/0" ]) );
    ( "probe e06 variant payload non-canonical int",
      [ ("v", Ir_types.Variant [ ("A", Ir_types.Int) ]) ],
      trace "{\"tag\":\"A\",\"value\":{\"#bigint\":\"007\"}}",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/value" ]) );
    ( "probe e07 map value non-canonical int",
      [ ("v", Ir_types.Map (Ir_types.Str, Ir_types.Int)) ],
      trace "{\"#map\":[[\"k\",{\"#bigint\":\"007\"}]]}",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/0/1" ]) );
    ( "probe c12 non-string tag at a str position",
      [ ("v", Ir_types.Str) ],
      trace "{\"tag\":true,\"value\":true}",
      Refuse (10, [ "variant tag" ]) );
    ( "probe c07 007 at an int",
      [ ("v", Ir_types.Int) ],
      trace "{\"#bigint\":\"007\"}",
      Refuse (12, [ "non-canonical integer text" ]) );
    ( "probe c08 -0 at an int",
      [ ("v", Ir_types.Int) ],
      trace "{\"#bigint\":\"-0\"}",
      Refuse (12, [ "non-canonical integer text" ]) );
    ( "probe c09 00 at an int",
      [ ("v", Ir_types.Int) ],
      trace "{\"#bigint\":\"00\"}",
      Refuse (12, [ "non-canonical integer text" ]) );
    ( "probe c11 non-canonical in a list",
      [ ("v", Ir_types.List Ir_types.Int) ],
      trace "[{\"#bigint\":\"007\"}]",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/0" ]) );
    ( "probe c31 non-canonical map key",
      [ ("v", Ir_types.Map (Ir_types.Int, Ir_types.Int)) ],
      trace "{\"#map\":[[{\"#bigint\":\"007\"},{\"#bigint\":\"2\"}]]}",
      Refuse (12, [ "non-canonical integer text"; "states/0/v/0/0" ]) );
    ( "probe c19 loop as an exponent",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"loop\":1e0,\"states\":[{\"v\":{\"#bigint\":\"1\"}},{\"v\":{\"#bigint\":\"2\"}}]}",
      Refuse (7, [ "loop must be an integer" ]) );
    ( "probe c21 index as an exponent",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"states\":[{\"#meta\":{\"index\":0e0},\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (6, [ "#meta.index at states/0"; "states/0/#meta" ]) );
    ( "probe c39 loop bad and state #meta bad",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"loop\":\"x\",\"states\":[{\"#meta\":7,\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (6, [ "#meta at states/0 is not an object"; "states/0/#meta" ]) );
    ( "probe c40 loop bad and params bad",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"loop\":\"x\",\"params\":{},\"states\":[{\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (7, [ "loop must be an integer" ]) );
    ( "probe c42 bad index and bad loop",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"loop\":\"x\",\"states\":[{\"#meta\":{\"index\":\"z\"},\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (6, [ "#meta.index at states/0"; "states/0/#meta" ]) );
    ( "probe c23 object at params",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"params\":{},\"states\":[{\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (8, [ "params must be an array, got object" ]) );
    ( "probe c24 number at params",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"params\":7,\"states\":[{\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (8, [ "params must be an array, got integer" ]) );
    ( "probe c32 state #meta not an object",
      [ ("v", Ir_types.Int) ],
      "{\"vars\":[\"v\"],\"states\":[{\"#meta\":7,\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (6, [ "#meta at states/0 is not an object"; "states/0/#meta" ]) );
    ( "probe c33 vars missing",
      [ ("v", Ir_types.Int) ],
      "{\"states\":[{\"v\":{\"#bigint\":\"1\"}}]}",
      Refuse (2, [ "vars is missing" ]) );
    ( "probe c14 tag/value at a record",
      [
        ("v", Ir_types.Record [ ("tag", Ir_types.Str); ("value", Ir_types.Str) ]);
      ],
      trace "{\"tag\":\"a\",\"value\":\"b\"}",
      Refuse (16, [ "collision" ]) );
    ( "probe c15 UNIT at a record",
      [ ("v", Ir_types.Record [ ("tag", Ir_types.Str) ]) ],
      trace "{\"tag\":\"UNIT\"}",
      Refuse (16, [ "collision" ]) );
    ( "probe c52 one-member non-UNIT tag record",
      [ ("v", Ir_types.Record [ ("tag", Ir_types.Bool) ]) ],
      trace "{\"tag\":true}",
      Accept );
    ( "probe c53 one-member non-UNIT tag at a str position",
      [ ("v", Ir_types.Str) ],
      trace "{\"tag\":true}",
      Refuse (13, [ "cannot be typed" ]) );
    ( "probe c54 tag/value at a variant position",
      [ ("v", Ir_types.Variant [ ("A", Ir_types.Bool) ]) ],
      trace "{\"tag\":\"A\",\"value\":true}",
      Accept );
    ( "probe c55 UNIT at a unit position",
      [ ("v", Ir_types.Tuple []) ],
      trace "{\"tag\":\"UNIT\"}",
      Accept );
  ]

let test_probe_rows () =
  List.iter
    (fun (label, decls, raw, verdict) -> check_probe label decls raw verdict)
    probe_rows

(* A one-member tag object whose tag value is not the string UNIT is a record
   at every position. The pinned library refuses the shape as an ambiguous
   record shape before the declared type is read, so the anchor suppresses that
   refusal and lets the declared type decide: a record-typed position accepts
   the form, and any other position refuses it under class 13 with the
   typed-pass wording. *)
let test_one_member_tag_record () =
  check_accepted "one-member non-UNIT tag record"
    [ ("v", Ir_types.Record [ ("tag", Ir_types.Bool) ]) ]
    "{\"tag\":true}";
  check_class "one-member non-UNIT tag at a str position"
    [ ("v", Ir_types.Str) ]
    "{\"tag\":true}" 13

let suite =
  [
    Alcotest.test_case "one-member non-UNIT tag record" `Quick
      test_one_member_tag_record;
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
    Alcotest.test_case "CLI library-refused record forms" `Quick
      test_cli_library_refused_record_forms;
    Alcotest.test_case "CLI nested non-canonical int text" `Quick
      test_cli_nested_non_canonical_int;
    Alcotest.test_case "CLI nested structural refusal at int" `Quick
      test_cli_nested_structural_int;
    Alcotest.test_case "CLI nested null inside the shape" `Quick
      test_cli_nested_null_shape;
    Alcotest.test_case "CLI nested well-formed list accepted" `Quick
      test_cli_nested_accepted;
    Alcotest.test_case "probe table ruled verdicts" `Quick test_probe_rows;
  ]
