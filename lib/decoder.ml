[@@@ocaml.text "/*"]

(** Copyright 2026, Phill Clarke *)

(** SPDX-License-Identifier: AGPL-3.0-or-later *)

[@@@ocaml.text "/*"]

(* ITF trace decoder. Every unhandled shape is a refusal with a class,
   stage, JSON path and byte offset where one exists. Licence:
   AGPL-3.0-or-later; see README.md. *)

type refusal = {
  stage : string;
  klass : int;
  message : string;
  path : string option;
  offset : int option;
}

exception Refuse of int * string * string option * int option

(** Raise [Refuse] carrying [klass], the formatted detail and the optional JSON
    path and byte offset. *)
let refuse klass ?path ?offset fmt =
  Printf.ksprintf
    (fun detail -> raise (Refuse (klass, detail, path, offset)))
    fmt

(** Append [name] to [path], or return [name] when [path] is empty. *)
let child path name = if path = "" then name else path ^ "/" ^ name

(** Refuse class 2 on the first member name that occurs more than once,
    reporting the offending path under [base]. *)
let check_duplicates ~base members =
  match Json_ast.duplicate_names members with
  | [] -> ()
  | name :: _ ->
      let path = child base name in
      refuse 2 ~path "duplicate member name %s at %s" name path

type trace_meta = {
  format : string option;
  source : string option;
  status : string option;
  description : string option;
  timestamp : string option;
  source_type : string option;
  status_type : string option;
}

type state = {
  index : int;
  values : (string * Itf_value.t) list;
  meta : Json_ast.t option;
}

type trace = {
  meta : trace_meta;
  vars : string list;
  states : state list;
  loop : int option;
  params : string list;
  unknown_top_level_fields : string list;
  ignored_vars : string list;
  source_mismatch : bool;
  sha256 : string;
}

(** A metadata record with every field absent. *)
let empty_meta =
  {
    format = None;
    source = None;
    status = None;
    description = None;
    timestamp = None;
    source_type = None;
    status_type = None;
  }

(** The string value of member [key], or [None] when the member is absent or is
    not a JSON string. *)
let string_option key members =
  match List.assoc_opt key members with
  | Some (Json_ast.String s) -> Some s
  | _ -> None

(** The JSON type name of member [key] when it is present and is not a string,
    or [None]. *)
let non_string_type key members =
  match List.assoc_opt key members with
  | Some (Json_ast.String _) | None -> None
  | Some value -> Some (Json_ast.json_type_name value)

(** Convert [f] to an int by truncation, or [None] when it lies outside the int
    range. *)
let float_to_int (f : float) : int option =
  if f > float_of_int max_int || f < float_of_int min_int then None
  else Some (int_of_float f)

(** The variable name segment of a states/<index>/<var> path, or "?" for any
    other shape. *)
let path_var path =
  match String.split_on_char '/' path with
  | "states" :: _ :: var :: _ -> var
  | _ -> "?"

(** The index segment of a states/<index>/... path, or "?" for any other shape.
*)
let path_state path =
  match String.split_on_char '/' path with
  | "states" :: index :: _ -> index
  | _ -> "?"

(** Refuse class 13 at [path] for a value that cannot be typed against its
    variable's declared type. *)
let type_error ~path =
  refuse 13 ~path
    "value at %s cannot be typed against the declared type of variable %s in \
     state %s"
    path (path_var path) (path_state path)

(** Refuse class 16 for an object at [path] carrying the [keys] members, which
    reads both as a record and as [reading] under the type-blind
    deserialisation. *)
let collision ~path keys reading =
  refuse 16 ~path
    "collision at %s (variable %s, state %s): the object takes the %s keys and \
     reads as a record field set under the specification and as %s under the \
     evaluator's type-blind deserialisation; the record/%s collision is \
     refused"
    path (path_var path) (path_state path) keys reading reading

(** True when [s] is a non-empty run of decimal digits, optionally preceded by a
    minus sign. *)
let is_decimal_text s =
  let n = String.length s in
  n <> 0
  &&
  let start = if s.[0] = '-' then 1 else 0 in
  start < n
  &&
  let ok = ref true in
  for i = start to n - 1 do
    if not (s.[i] >= '0' && s.[i] <= '9') then ok := false
  done;
  !ok

(** Strip leading zeros from [s], returning "0" for an empty or all-zero string.
*)
let canonical_chunk s =
  let n = String.length s in
  if n = 0 then "0"
  else
    let i = ref 0 in
    while !i < n - 1 && s.[!i] = '0' do
      incr i
    done;
    String.sub s !i (n - !i)

(** The magnitude limit of a signed 64-bit integer as a decimal string. *)
let i64_limit = "9223372036854775808"

(* The deadline is a bound on the whole run (R6). Every visited node reads the
   clock so an expiry inside one value reports at stage decode within one
   node's work; a node counter multiplied that floor by the interval. The
   clock is a parameter and the counters are carried in the pass, so a test
   scripts the expiry at an exact node instead of measuring one.

   [deadline_stats] carries the counters: [ticks] counts the deadline checks
   fired and [nodes] the value nodes visited. One check per node is the
   property the descent holds, so the two counters agree on every pass, and a
   caller that keeps its own record reads both after the pass. *)

type deadline_stats = { mutable ticks : int; mutable nodes : int }

type descent = {
  deadline_at : float option;
  now : unit -> float;
  stats : deadline_stats;
}

(** Fresh counters for one instrumented pass. *)
let fresh_stats () = { ticks = 0; nodes = 0 }

(** Turn a remaining duration in seconds into an absolute deadline, or [None]
    when no duration was given. *)
let absolute_deadline ?(now = Unix.gettimeofday) = function
  | None -> None
  | Some remaining -> Some (now () +. remaining)

(** True when an absolute deadline is set and [now] has reached it. *)
let deadline_expired ?(now = Unix.gettimeofday) = function
  | Some at -> now () >= at
  | None -> false

(** Refuse class 0 naming [checkpoint] once the deadline has expired. *)
let check_deadline ?(now = Unix.gettimeofday) deadline_at checkpoint =
  if deadline_expired ~now deadline_at then
    refuse 0 "the deadline expired during the decode of the trace (%s)"
      checkpoint

(** Consult the deadline once and count the check. *)
let tick_descent descent =
  descent.stats.ticks <- descent.stats.ticks + 1;
  check_deadline ~now:descent.now descent.deadline_at "during the value descent"

(** Record one visited value node and consult the deadline at it. *)
let enter_node descent =
  descent.stats.nodes <- descent.stats.nodes + 1;
  tick_descent descent

(** Decode a Rust big-integer object (fields s, e and c) at [path] into an
    integer value, refusing class 12 when a field is malformed or the value
    falls outside the i64 range. *)
let decode_rust_bigint ~descent ~path members =
  let field key =
    match List.assoc_opt key members with
    | Some value -> value
    | None ->
        refuse 12 ~path "malformed Rust big-integer at %s: missing %s" path key
  in
  let bigint_text key value =
    match value with
    | Json_ast.Object [ (name, Json_ast.String text) ] when name = "#bigint" ->
        text
    | _ ->
        refuse 12 ~path
          "malformed Rust big-integer at %s: field %s is not a #bigint string"
          path key
  in
  let sign_text = bigint_text "s" (field "s") in
  if sign_text <> "1" && sign_text <> "-1" then
    refuse 12 ~path
      "malformed Rust big-integer at %s: field s sign text %s is not canonical"
      path sign_text;
  let exponent_text = bigint_text "e" (field "e") in
  let exponent_ok =
    exponent_text = "0"
    || String.length exponent_text > 0
       && exponent_text.[0] >= '1'
       && exponent_text.[0] <= '9'
       && String.for_all (fun c -> c >= '0' && c <= '9') exponent_text
  in
  if not exponent_ok then
    refuse 12 ~path
      "malformed Rust big-integer at %s: field e exponent text %s is not \
       canonical"
      path exponent_text;
  let chunks =
    match field "c" with
    | Json_ast.Array chunks ->
        List.map
          (fun chunk ->
            enter_node descent;
            bigint_text "c" chunk)
          chunks
    | _ ->
        refuse 12 ~path
          "malformed Rust big-integer at %s: field c is not an array" path
  in
  List.iter
    (fun text ->
      enter_node descent;
      if text = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') text)
      then
        refuse 12 ~path
          "malformed Rust big-integer at %s: field c carries a non-decimal \
           chunk"
          path)
    chunks;
  let chunks =
    List.map
      (fun text ->
        enter_node descent;
        canonical_chunk text)
      chunks
  in
  if
    List.exists
      (fun s ->
        enter_node descent;
        String.length s > 14)
      chunks
  then
    refuse 12 ~path "malformed Rust big-integer at %s: a chunk exceeds the base"
      path;
  let values =
    List.map
      (fun text ->
        enter_node descent;
        int_of_string text)
      chunks
  in
  let count = List.length values in
  if count = 0 then
    refuse 12 ~path "malformed Rust big-integer at %s: field c is empty" path;
  let leading = List.hd values in
  let last = List.nth values (count - 1) in
  if leading = 0 then
    refuse 12 ~path "malformed Rust big-integer at %s: leading chunk is zero"
      path;
  if last = 0 then
    refuse 12 ~path
      "malformed Rust big-integer at %s: last stored chunk is zero" path;
  if String.length exponent_text > 2 then
    refuse 12 ~path
      "malformed Rust big-integer at %s: exponent e is outside the i64 range"
      path;
  let exponent = int_of_string exponent_text in
  let width = exponent + 1 in
  let groups = (width + 13) / 14 in
  if count > groups then
    refuse 12 ~path
      "malformed Rust big-integer at %s: chunk count exceeds the exponent's \
       group count"
      path;
  let leading_digits = String.length (List.hd chunks) in
  if leading_digits + (14 * (groups - 1)) <> width then
    refuse 12 ~path
      "malformed Rust big-integer at %s: chunk width does not match the \
       exponent"
      path;
  if width > 19 then
    refuse 12 ~path
      "malformed Rust big-integer at %s: value is outside the i64 range" path;
  let buf = Buffer.create width in
  Buffer.add_string buf (List.hd chunks);
  List.iteri
    (fun i chunk ->
      enter_node descent;
      if i > 0 then
        Buffer.add_string buf
          (String.make (14 - String.length chunk) '0' ^ chunk))
    chunks;
  let built = Buffer.contents buf in
  let built =
    if String.length built < width then
      built ^ String.make (width - String.length built) '0'
    else built
  in
  if String.length built <> width then
    refuse 12 ~path
      "malformed Rust big-integer at %s: decimal width is inconsistent" path;
  if width = 19 then begin
    if sign_text = "1" && built >= i64_limit then
      refuse 12 ~path
        "malformed Rust big-integer at %s: positive magnitude is outside the \
         i64 range"
        path;
    if sign_text = "-1" && built > i64_limit then
      refuse 12 ~path
        "malformed Rust big-integer at %s: negative magnitude is outside the \
         i64 range"
        path
  end;
  Itf_value.Int (if sign_text = "-1" then "-" ^ built else built)

(** Decode [json] at [path] into a value, using [ty] to type list, set, map,
    tuple and record elements. Refuses class 9, 10, 11 or 13 on a misplaced or
    unknown # constructor, a bare number, an unserialisable value or a null. *)
let rec decode_value ~descent ~ty ~path json =
  enter_node descent;
  match json with
  | Json_ast.Bool b -> Itf_value.Bool b
  | Json_ast.String s -> Itf_value.Str s
  | Json_ast.Null -> type_error ~path
  | Json_ast.Number _ -> refuse 10 ~path "bare JSON number at %s" path
  | Json_ast.Array items ->
      let elem_ty =
        match ty with Some (Ir_types.List t) -> Some t | _ -> None
      in
      Itf_value.List
        (List.mapi
           (fun i item ->
             decode_value ~descent ~ty:elem_ty
               ~path:(child path (string_of_int i))
               item)
           items)
  | Json_ast.Object members -> (
      check_duplicates ~base:path members;
      let hash_members =
        List.filter
          (fun (key, _) -> String.length key > 0 && key.[0] = '#')
          members
      in
      match hash_members with
      | [] -> decode_plain_object ~descent ~ty ~path members
      | [ (key, value) ] -> (
          if List.length members > 1 then
            refuse 9 ~path
              "the # constructor %s at %s appears beside other object members"
              key path;
          match key with
          | "#bigint" -> (
              match value with
              | Json_ast.String text when is_decimal_text text ->
                  Itf_value.Int text
              | _ ->
                  refuse 10 ~path "#bigint at %s is not a decimal string" path)
          | "#tup" -> (
              match value with
              | Json_ast.Array items ->
                  let slots =
                    match ty with
                    | Some (Ir_types.Tuple slots) -> slots
                    | _ -> []
                  in
                  Itf_value.Tuple
                    (List.mapi
                       (fun i item ->
                         decode_value ~descent ~ty:(List.nth_opt slots i)
                           ~path:(child path (string_of_int i))
                           item)
                       items)
              | _ -> refuse 10 ~path "#tup at %s is not an array" path)
          | "#set" -> (
              match value with
              | Json_ast.Array items ->
                  let elem_ty =
                    match ty with Some (Ir_types.Set t) -> Some t | _ -> None
                  in
                  Itf_value.Set
                    (List.mapi
                       (fun i item ->
                         decode_value ~descent ~ty:elem_ty
                           ~path:(child path (string_of_int i))
                           item)
                       items)
              | _ -> refuse 10 ~path "#set at %s is not an array" path)
          | "#map" -> (
              match value with
              | Json_ast.Array entries ->
                  let key_ty, value_ty =
                    match ty with
                    | Some (Ir_types.Map (k, v)) -> (Some k, Some v)
                    | _ -> (None, None)
                  in
                  Itf_value.Map
                    (List.mapi
                       (fun i entry ->
                         match entry with
                         | Json_ast.Array [ k; v ] ->
                             ( decode_value ~descent ~ty:key_ty
                                 ~path:(child path (string_of_int i) ^ "/0")
                                 k,
                               decode_value ~descent ~ty:value_ty
                                 ~path:(child path (string_of_int i) ^ "/1")
                                 v )
                         | _ ->
                             refuse 10 ~path
                               "#map entry at %s is not a two-element array"
                               path)
                       entries)
              | _ -> refuse 10 ~path "#map at %s is not an array" path)
          | "#unserializable" ->
              refuse 11 ~path "#unserializable value at %s" path
          | other -> refuse 9 ~path "unknown # constructor %s at %s" other path)
      | _ ->
          let names =
            String.concat ", " (List.map (fun (key, _) -> key) hash_members)
          in
          refuse 9 ~path "more than one # key at %s: %s" path names)

and decode_plain_object ~descent ~ty ~path members =
  let exact_two =
    List.length members = 2
    && List.mem_assoc "tag" members
    && List.mem_assoc "value" members
  in
  if exact_two then
    begin match ty with
    | Some (Ir_types.Record _) -> collision ~path "tag/value" "a variant"
    | _ -> (
        match List.assoc "tag" members with
        | Json_ast.String tag ->
            let payload_ty =
              match ty with
              | Some (Ir_types.Variant variants) -> List.assoc_opt tag variants
              | _ -> None
            in
            Itf_value.Variant
              ( tag,
                decode_value ~descent ~ty:payload_ty ~path:(child path "value")
                  (List.assoc "value" members) )
        | _ -> refuse 10 ~path "variant tag at %s is not a string" path)
    end
  else
    match members with
    | [ ("tag", Json_ast.String "UNIT") ] -> (
        match ty with
        | Some (Ir_types.Record _) -> collision ~path "tag/UNIT" "a unit"
        | _ -> Itf_value.Unit)
    | _ -> (
        let exact_three =
          List.length members = 3
          && List.mem_assoc "s" members && List.mem_assoc "e" members
          && List.mem_assoc "c" members
        in
        match ty with
        | Some Ir_types.Int when exact_three ->
            decode_rust_bigint ~descent ~path members
        | _ ->
            Itf_value.Record
              (List.map
                 (fun (key, value) ->
                   let field_ty =
                     match ty with
                     | Some (Ir_types.Record fields) ->
                         List.assoc_opt key fields
                     | _ -> None
                   in
                   ( key,
                     decode_value ~descent ~ty:field_ty ~path:(child path key)
                       value ))
                 members))

(** Check [value] against [ty] at [path], refusing class 13 on a mismatch or an
    unresolved declared type and class 16 when a record position receives a
    variant or unit shape. *)
let rec check_type ~descent ~ty ~path value =
  enter_node descent;
  match (ty, value) with
  | Ir_types.Int, Itf_value.Int _
  | Ir_types.Str, Itf_value.Str _
  | Ir_types.Bool, Itf_value.Bool _ ->
      ()
  | Ir_types.List elem, Itf_value.List items ->
      List.iteri
        (fun i item ->
          check_type ~descent ~ty:elem ~path:(child path (string_of_int i)) item)
        items
  | Ir_types.Set elem, Itf_value.Set items ->
      List.iteri
        (fun i item ->
          check_type ~descent ~ty:elem ~path:(child path (string_of_int i)) item)
        items
  | Ir_types.Tuple slots, Itf_value.Tuple items ->
      if List.length slots <> List.length items then type_error ~path
      else
        let rec loop i slots items =
          match (slots, items) with
          | [], [] -> ()
          | slot :: slots, item :: items ->
              check_type ~descent ~ty:slot
                ~path:(child path (string_of_int i))
                item;
              loop (i + 1) slots items
          | _ -> type_error ~path
        in
        loop 0 slots items
  | Ir_types.Tuple [], Itf_value.Unit -> ()
  | Ir_types.Map (key_ty, value_ty), Itf_value.Map entries ->
      List.iteri
        (fun i (k, v) ->
          check_type ~descent ~ty:key_ty
            ~path:(child path (string_of_int i) ^ "/0")
            k;
          check_type ~descent ~ty:value_ty
            ~path:(child path (string_of_int i) ^ "/1")
            v)
        entries
  | Ir_types.Record fields, Itf_value.Record actual ->
      let expected = List.map fst fields in
      let got = List.map fst actual in
      let sorted = List.sort String.compare in
      if sorted expected <> sorted got then type_error ~path
      else
        List.iter
          (fun (key, field_ty) ->
            match List.assoc_opt key actual with
            | Some value ->
                check_type ~descent ~ty:field_ty ~path:(child path key) value
            | None -> type_error ~path)
          fields
  | Ir_types.Record _, Itf_value.Variant _ | Ir_types.Record _, Itf_value.Unit
    ->
      collision ~path "tag/value" "a variant or unit"
  | Ir_types.Variant variants, Itf_value.Variant (tag, payload) -> (
      match List.assoc_opt tag variants with
      | Some payload_ty ->
          check_type ~descent ~ty:payload_ty ~path:(child path "value") payload
      | None -> type_error ~path)
  | Ir_types.Unresolved why, _ ->
      refuse 13 ~path
        "the declared type of variable %s in state %s cannot be resolved: %s"
        (path_var path) (path_state path) why
  | _, _ -> type_error ~path

(* The library bridge. Parse and structural decode run in itf-ocaml.itf; the
   typed phase below keeps the declaration-directed work. Licence:
   AGPL-3.0-or-later; see README.md. *)

module Lib = struct
  let path (node : Itf.Json_ast.t) = Itf.Json_ast.path_to_string node.path

  let has_suffix text suffix =
    let n = String.length suffix in
    String.length text >= n
    && String.sub text (String.length text - n) n = suffix

  let rec to_json (node : Itf.Json_ast.t) : Json_ast.t =
    match node.Itf.Json_ast.node with
    | Itf.Json_ast.Null -> Json_ast.Null
    | Itf.Json_ast.Bool value -> Json_ast.Bool value
    | Itf.Json_ast.Number text -> Json_ast.Number text
    | Itf.Json_ast.String text -> Json_ast.String text
    | Itf.Json_ast.Array items -> Json_ast.Array (List.map to_json items)
    | Itf.Json_ast.Object members ->
        Json_ast.Object
          (List.map
             (fun (member : Itf.Json_ast.member) ->
               (member.key, to_json member.value))
             members)

  let map_states transform (root : Itf.Json_ast.t) : Itf.Json_ast.t =
    match root.Itf.Json_ast.node with
    | Itf.Json_ast.Object members ->
        {
          root with
          node =
            Itf.Json_ast.Object
              (List.map
                 (fun (member : Itf.Json_ast.member) ->
                   if member.key = "states" then
                     match member.value.Itf.Json_ast.node with
                     | Itf.Json_ast.Array items ->
                         {
                           member with
                           value =
                             {
                               member.value with
                               node =
                                 Itf.Json_ast.Array (List.map transform items);
                             };
                         }
                     | _ -> member
                   else member)
                 members);
        }
    | _ -> root

  (* A placeholder member: a shape-neutral value for a declared name the input
     state omits. *)
  let placeholder name =
    {
      Itf.Json_ast.key = name;
      key_offset = 0;
      value =
        {
          offset = 0;
          path = Itf.Json_ast.Origin;
          node = Itf.Json_ast.Bool true;
        };
    }

  (* The structure pass sees only the declared names, so the vars member is
     narrowed to the same set. The library requires every declared name in
     every state, and the ignored members are removed from the states. A name
     the state omits is filled with a shape-neutral placeholder: the missing
     variable is the anchor's refusal (class 5), decided by the typed phase. *)
  let keep_values names (state : Itf.Json_ast.t) =
    match state.Itf.Json_ast.node with
    | Itf.Json_ast.Object members ->
        let kept =
          List.filter
            (fun (member : Itf.Json_ast.member) ->
              member.key = "#meta" || List.mem member.key names)
            members
        in
        let present =
          List.map (fun (member : Itf.Json_ast.member) -> member.key) kept
        in
        let filled =
          List.filter_map
            (fun name ->
              if List.mem name present then None else Some (placeholder name))
            names
        in
        { state with node = Itf.Json_ast.Object (kept @ filled) }
    | _ -> state

  (* Every state that omits a declared name gains a shape-neutral placeholder
     member: the library refuses a state whose declared variables are absent,
     and the missing-variable refusal is the anchor's (class 5), decided by the
     typed phase. *)
  let shape_state names (state : Itf.Json_ast.t) =
    match state.Itf.Json_ast.node with
    | Itf.Json_ast.Object members ->
        let shaped =
          List.map
            (fun (member : Itf.Json_ast.member) ->
              if member.key = "#meta" then member
              else
                {
                  member with
                  value = { member.value with node = Itf.Json_ast.Bool true };
                })
            members
        in
        let present =
          List.map (fun (member : Itf.Json_ast.member) -> member.key) shaped
        in
        let filled =
          List.filter_map
            (fun name ->
              if List.mem name present then None else Some (placeholder name))
            names
        in
        { state with node = Itf.Json_ast.Object (shaped @ filled) }
    | _ -> state

  (* The variable names the document declares, in order, as far as the vars
     member carries them. *)
  let declared_names (root : Itf.Json_ast.t) =
    match root.Itf.Json_ast.node with
    | Itf.Json_ast.Object members -> (
        match
          List.find_opt
            (fun (member : Itf.Json_ast.member) -> member.key = "vars")
            members
        with
        | Some { value = { node = Itf.Json_ast.Array items; _ }; _ } ->
            List.filter_map
              (fun (item : Itf.Json_ast.t) ->
                match item.Itf.Json_ast.node with
                | Itf.Json_ast.String name -> Some name
                | _ -> None)
              items
        | _ -> [])
    | _ -> []

  let shape_tree root = map_states (shape_state (declared_names root)) root

  (* The structure pass sees only the declared names, so the vars member is
     narrowed to the same set. The library requires every declared name in
     every state, and the ignored members are removed from the states. *)
  let keep_vars names (root : Itf.Json_ast.t) : Itf.Json_ast.t =
    match root.Itf.Json_ast.node with
    | Itf.Json_ast.Object members ->
        {
          root with
          node =
            Itf.Json_ast.Object
              (List.map
                 (fun (member : Itf.Json_ast.member) ->
                   if member.key = "vars" then
                     match member.value.Itf.Json_ast.node with
                     | Itf.Json_ast.Array items ->
                         {
                           member with
                           value =
                             {
                               member.value with
                               node =
                                 Itf.Json_ast.Array
                                   (List.filter
                                      (fun (item : Itf.Json_ast.t) ->
                                        match item.Itf.Json_ast.node with
                                        | Itf.Json_ast.String name ->
                                            List.mem name names
                                        | _ -> true)
                                      items);
                             };
                         }
                     | _ -> member
                   else member)
                 members);
        }
    | _ -> root

  let value_tree ~names root =
    keep_vars names (map_states (keep_values names) root)

  (* The acceptance a declared type gives a value, over the anchor JSON form.
     It mirrors the typed check without refusals, for the one class decision
     that depends on a record whose fields accept a structurally malformed
     object. *)
  let rec accepts_json (ty : Ir_types.ty) (json : Json_ast.t) =
    match (ty, json) with
    | Ir_types.Int, Json_ast.Object [ ("#bigint", Json_ast.String text) ] ->
        Itf.Value.is_grammar_text text
    | Ir_types.Str, Json_ast.String _ -> true
    | Ir_types.Bool, Json_ast.Bool _ -> true
    | Ir_types.List item, Json_ast.Array items ->
        List.for_all (accepts_json item) items
    | Ir_types.Set item, Json_ast.Object [ ("#set", Json_ast.Array items) ] ->
        List.for_all (accepts_json item) items
    | Ir_types.Tuple slots, Json_ast.Object [ ("#tup", Json_ast.Array items) ]
      ->
        List.length slots = List.length items
        && List.for_all2 accepts_json slots items
    | Ir_types.Tuple [], Json_ast.Object [ ("tag", Json_ast.String "UNIT") ] ->
        true
    | ( Ir_types.Map (key, item),
        Json_ast.Object [ ("#map", Json_ast.Array entries) ] ) ->
        List.for_all
          (function
            | Json_ast.Array [ k; v ] ->
                accepts_json key k && accepts_json item v
            | _ -> false)
          entries
    | Ir_types.Record fields, Json_ast.Object members ->
        let names = List.sort String.compare (List.map fst fields) in
        let actual = List.sort String.compare (List.map fst members) in
        names = actual
        && List.for_all
             (fun (name, field_ty) ->
               match List.assoc_opt name members with
               | Some field -> accepts_json field_ty field
               | None -> false)
             fields
    | ( Ir_types.Variant variants,
        Json_ast.Object [ ("tag", Json_ast.String tag); ("value", payload) ] )
      -> (
        match List.assoc_opt tag variants with
        | Some payload_ty -> accepts_json payload_ty payload
        | None -> false)
    | _ -> false

  (* The node a logical path names. The library's paths index inside a
     #-constructor without naming it, so a segment that matches no member of a
     single-member wrapper object indexes the wrapper's array: a set or tuple
     element by position, and a map entry by position followed by the entry
     side ("0" the key, "1" the value). *)
  let rec node_at (json : Json_ast.t) segments =
    match (segments, json) with
    | [], json -> Some json
    | segment :: rest, Json_ast.Object members -> (
        match List.assoc_opt segment members with
        | Some value -> node_at value rest
        | None -> (
            match members with
            | [ ("#set", Json_ast.Array items) ]
            | [ ("#tup", Json_ast.Array items) ] -> (
                match int_of_string_opt segment with
                | Some index when index >= 0 && index < List.length items ->
                    node_at (List.nth items index) rest
                | _ -> None)
            | [ ("#map", Json_ast.Array entries) ] -> (
                match (int_of_string_opt segment, rest) with
                | Some index, side :: more
                  when index >= 0 && index < List.length entries -> (
                    match (List.nth entries index, side) with
                    | Json_ast.Array [ key; _ ], "0" -> node_at key more
                    | Json_ast.Array [ _; value ], "1" -> node_at value more
                    | _ -> None)
                | _ -> None)
            | _ -> None))
    | segment :: rest, Json_ast.Array items -> (
        match int_of_string_opt segment with
        | Some index when index >= 0 && index < List.length items ->
            node_at (List.nth items index) rest
        | _ -> None)
    | _ -> None

  let split path = String.split_on_char '/' path

  let value_root path =
    match split path with
    | "states" :: index :: "#meta" :: _ ->
        Some (Printf.sprintf "states/%s" index)
    | "states" :: index :: name :: _ ->
        Some (Printf.sprintf "states/%s/%s" index name)
    | _ -> None

  let exact_shape = function
    | Json_ast.Object members ->
        List.sort String.compare (List.map fst members) = [ "c"; "e"; "s" ]
    | _ -> false

  let parent_path path =
    match List.rev (split path) with
    | _ :: rest -> String.concat "/" (List.rev rest)
    | [] -> ""

  let child_path path segment =
    if path = "" then segment else path ^ "/" ^ segment

  (* The shape object a member refusal belongs to: s and e drop one segment,
     c drops itself, and a c element drops c and its index. *)
  let shape_base path =
    match List.rev (split path) with
    | "s" :: _ | "e" :: _ | "c" :: _ -> Some (parent_path path)
    | index :: "c" :: _ when int_of_string_opt index <> None ->
        Some (parent_path (parent_path path))
    | _ -> None

  let inside_shape root path =
    match shape_base path with
    | None -> false
    | Some base -> (
        match node_at root (split base) with
        | Some node -> exact_shape node
        | None -> false)

  let object_at root path =
    match node_at root (split path) with
    | Some (Json_ast.Object members) -> Some members
    | _ -> None

  let hash_keys_at root path =
    match object_at root path with
    | Some members ->
        List.filter_map
          (fun (key, _) ->
            if String.length key > 0 && key.[0] = '#' then Some key else None)
          members
    | None -> []

  let hash_key_at root path =
    match hash_keys_at root path with key :: _ -> key | [] -> "#"

  (* The exact two-key tag/value object whose tag is not a string. The library
     decodes the tag member as a record field, so a value-form refusal there is
     reported under the anchor's malformed-variant rule at the object path. *)
  let malformed_variant root path =
    match List.rev (split path) with
    | "tag" :: rest -> (
        let parent = String.concat "/" (List.rev rest) in
        match node_at root (split parent) with
        | Some (Json_ast.Object members)
          when List.length members = 2
               && List.mem_assoc "tag" members
               && List.mem_assoc "value" members -> (
            match List.assoc "tag" members with
            | Json_ast.String _ -> None
            | _ -> Some parent)
        | _ -> None)
    | _ -> None

  (* The declared type at a path, descended through the declared type the way
     the typed pass descends: list and set elements, tuple slots, record
     fields, map entry key or value, and a variant payload. The path is the
     logical path the library reports, so the set, tuple and map rebasing is
     already applied. *)
  let rec type_at_segments root ty path segments =
    match segments with
    | [] -> Some ty
    | segment :: rest -> (
        let next = child_path path segment in
        match ty with
        | Ir_types.List item | Ir_types.Set item -> (
            match int_of_string_opt segment with
            | Some _ -> type_at_segments root item next rest
            | None -> None)
        | Ir_types.Tuple slots -> (
            match int_of_string_opt segment with
            | Some index -> (
                match List.nth_opt slots index with
                | Some slot -> type_at_segments root slot next rest
                | None -> None)
            | None -> None)
        | Ir_types.Map (key, value) -> (
            match rest with
            | side :: more when side = "0" ->
                type_at_segments root key (child_path next side) more
            | side :: more when side = "1" ->
                type_at_segments root value (child_path next side) more
            | _ -> None)
        | Ir_types.Record fields -> (
            match List.assoc_opt segment fields with
            | Some field -> type_at_segments root field next rest
            | None -> None)
        | Ir_types.Variant variants -> (
            match (segment, node_at root (split path)) with
            | "value", Some (Json_ast.Object members) -> (
                match List.assoc_opt "tag" members with
                | Some (Json_ast.String tag) -> (
                    match List.assoc_opt tag variants with
                    | Some payload -> type_at_segments root payload next rest
                    | None -> None)
                | _ -> None)
            | _ -> None)
        | _ -> None)

  let type_at root decls path =
    match split path with
    | "states" :: index :: name :: rest -> (
        match List.assoc_opt name decls with
        | Some ty ->
            type_at_segments root ty
              (String.concat "/" [ "states"; index; name ])
              rest
        | None -> None)
    | _ -> None

  (* The refusals the declared type settles against the library's type-blind
     reading. R17 forwards a malformed integer shape at a non-int position as a
     record when the declared type accepts it, and R14 reads a one-member tag
     object whose tag value is not the string UNIT as a record at every
     position. Both are refused by the library before the typed pass sees the
     anchor JSON, so the anchor suppresses them here and lets the declared type
     decide. The exact one-key {"tag":"UNIT"} object keeps its class-16 refusal
     at a record position. *)
  let declared_type_settles (r : Itf.Reader.refusal) ~root ~decls =
    let path = match r.path with Some path -> path | None -> "" in
    match r.kind with
    | Itf.Reader.Structural_bigint_shape -> (
        let base =
          match shape_base path with Some base -> base | None -> path
        in
        match type_at root decls base with
        | Some Ir_types.Int -> false
        | Some ty -> (
            match node_at root (split base) with
            | Some node -> accepts_json ty node
            | None -> false)
        | None -> false)
    | Itf.Reader.Ambiguous_record_shape -> (
        (* The family value-form rule: a one-member tag object whose tag value
           is not the string UNIT is a record. The pinned library refuses every
           one-member tag object before the declared type is read, so the anchor
           suppresses that refusal and lets the declared type decide. The exact
           {"tag":"UNIT"} object keeps its class-16 refusal at a record
           position. *)
        match node_at root (split path) with
        | Some (Json_ast.Object [ ("tag", Json_ast.String "UNIT") ]) -> false
        | Some (Json_ast.Object [ ("tag", _) ]) -> true
        | _ -> false)
    | _ -> false

  (* Map a library refusal to the anchor's class and wording. A format-level
     class is the library's; a split or position class is assigned here. *)
  let refusal (r : Itf.Reader.refusal) ~root ~decls =
    let path = match r.path with Some path -> path | None -> "" in
    match malformed_variant root path with
    | Some parent ->
        let klass, detail =
          match type_at root decls parent with
          | Some (Ir_types.Variant _) ->
              (10, Printf.sprintf "variant tag at %s is not a string" parent)
          | Some (Ir_types.Record _) ->
              ( 16,
                Printf.sprintf
                  "collision at %s: the object takes the tag/value keys and \
                   reads as a record field set under the specification and as \
                   a variant under the evaluator's type-blind deserialisation; \
                   the record/variant collision is refused"
                  parent )
          | _ ->
              ( 13,
                Printf.sprintf
                  "value at %s cannot be typed against the declared type of \
                   variable %s in state %s"
                  parent (path_var parent) (path_state parent) )
        in
        Refuse (klass, detail, Some parent, r.offset)
    | None ->
        let state_meta_refusal () =
          let base =
            match value_root path with Some base -> base | None -> path
          in
          let detail =
            if has_suffix path "index" then
              Printf.sprintf "#meta.index at %s is not an integer" base
            else Printf.sprintf "#meta at %s is not an object" base
          in
          (6, detail, Some (base ^ "/#meta"))
        in
        let klass, detail, refusal_path =
          match r.kind with
          | Itf.Reader.Json_syntax -> (1, "not JSON", Some path)
          | Itf.Reader.Invalid_utf8 -> (14, "invalid UTF-8", Some path)
          | Itf.Reader.Duplicate_member ->
              let name = match r.text with Some name -> name | None -> "" in
              ( 2,
                Printf.sprintf "duplicate member name %s at %s" name path,
                Some path )
          | Itf.Reader.Trace_shape ->
              let detail =
                if path = "vars" then
                  match node_at root (split "vars") with
                  | None -> "vars is missing"
                  | Some _ -> "vars must be an array"
                else if path = "states" then "states must be an array"
                else if path = "#meta" then "top-level #meta must be an object"
                else if String.length path > 5 && String.sub path 0 5 = "vars/"
                then
                  Printf.sprintf "vars element %s at %s is not a string"
                    (String.sub path 5 (String.length path - 5))
                    path
                else if path = "" then "top level is not an object"
                else Printf.sprintf "trace shape at %s" path
              in
              (2, detail, Some path)
          | Itf.Reader.State_shape ->
              (4, Printf.sprintf "state at %s is not an object" path, Some path)
          | Itf.Reader.Vars_name ->
              if path = "vars" then (15, "vars is empty", Some path)
              else
                ( 15,
                  Printf.sprintf "vars contains an empty name at %s" path,
                  Some path )
          | Itf.Reader.State_meta -> state_meta_refusal ()
          | Itf.Reader.Loop_shape ->
              (7, "loop must be an integer in the state range", Some "loop")
          | Itf.Reader.Params_shape ->
              let observed =
                match node_at root (split "params") with
                | Some node -> Json_ast.type_name node
                | None -> "absent"
              in
              ( 8,
                Printf.sprintf "params must be an array, got %s" observed,
                Some "params" )
          | Itf.Reader.Param_element ->
              ( 8,
                Printf.sprintf "params element at %s is not a string" path,
                Some path )
          | Itf.Reader.Hash_unknown ->
              ( 9,
                Printf.sprintf "unknown # constructor %s at %s"
                  (hash_key_at root path) path,
                Some path )
          | Itf.Reader.Hash_multiple ->
              ( 9,
                Printf.sprintf "more than one # key at %s: %s" path
                  (String.concat ", " (hash_keys_at root path)),
                Some path )
          | Itf.Reader.Hash_beside_member ->
              ( 9,
                Printf.sprintf
                  "the # constructor %s at %s appears beside other object \
                   members"
                  (hash_key_at root path) path,
                Some path )
          | Itf.Reader.Record_hash_field ->
              ( 9,
                Printf.sprintf "a record field name starts with # at %s: %s"
                  path (hash_key_at root path),
                Some path )
          | Itf.Reader.Ambiguous_record_shape ->
              (* Class 13 is the class this checker reports for a record-shaped
             value at a position whose declared type rejects it. *)
              (13, Printf.sprintf "ambiguous record shape at %s" path, Some path)
          | Itf.Reader.Bare_number ->
              (10, Printf.sprintf "bare JSON number at %s" path, Some path)
          | Itf.Reader.Set_shape ->
              (10, Printf.sprintf "#set at %s is not an array" path, Some path)
          | Itf.Reader.Tuple_shape ->
              (10, Printf.sprintf "#tup at %s is not an array" path, Some path)
          | Itf.Reader.Map_shape ->
              (10, Printf.sprintf "#map at %s is not an array" path, Some path)
          | Itf.Reader.Unserializable_shape ->
              (11, Printf.sprintf "#unserializable value at %s" path, Some path)
          | Itf.Reader.Null_value -> (
              match shape_base path with
              | Some base when inside_shape root path ->
                  let klass =
                    match type_at root decls base with
                    | Some Ir_types.Int -> 12
                    | _ -> 13
                  in
                  ( klass,
                    Printf.sprintf "null value inside the integer shape at %s"
                      base,
                    Some base )
              | _ -> (13, Printf.sprintf "null value at %s" path, Some path))
          | Itf.Reader.Non_decimal_integer_text
          | Itf.Reader.Non_canonical_integer_text
            when path = "loop" ->
              (7, "loop must be an integer in the state range", Some "loop")
          | Itf.Reader.Non_decimal_integer_text
          | Itf.Reader.Non_canonical_integer_text
            when has_suffix path "index" ->
              state_meta_refusal ()
          | Itf.Reader.Non_decimal_integer_text ->
              ( 10,
                Printf.sprintf "#bigint at %s is not a decimal string" path,
                Some path )
          | Itf.Reader.Non_canonical_integer_text ->
              let klass =
                match type_at root decls path with
                | Some Ir_types.Int -> 12
                | _ -> 13
              in
              ( klass,
                Printf.sprintf "non-canonical integer text at %s" path,
                Some path )
          | Itf.Reader.Structural_bigint_shape ->
              let base =
                match shape_base path with Some base -> base | None -> path
              in
              let klass =
                match type_at root decls base with
                | Some Ir_types.Int -> 12
                | Some ty -> (
                    match node_at root (split base) with
                    | Some node when accepts_json ty node -> 0
                    | _ -> 13)
                | None -> 13
              in
              ( klass,
                Printf.sprintf "integer shape at %s has a malformed member" base,
                Some base )
          | Itf.Reader.Max_depth ->
              ( 0,
                Printf.sprintf "the value nesting bound was exceeded at %s" path,
                Some path )
          | Itf.Reader.Cycle ->
              ( 0,
                Printf.sprintf "the value graph repeats a node at %s" path,
                Some path )
        in
        Refuse (klass, detail, refusal_path, r.offset)
end

(* The structural value walk: the type-independent checks over a declared
   variable's value. It runs before the library decodes the value tree, so a
   refusal that needs no declared type lands at stage decode before any
   declaration type exists. The walk also consults the deadline at every node
   and counts the nodes, which bounds the value size before the unbudgeted
   library call. *)
let rec walk_value ~descent ~path json =
  enter_node descent;
  match json with
  | Json_ast.Bool _ | Json_ast.String _ | Json_ast.Null -> ()
  | Json_ast.Number _ -> refuse 10 ~path "bare JSON number at %s" path
  | Json_ast.Array items ->
      List.iteri
        (fun i item ->
          walk_value ~descent ~path:(child path (string_of_int i)) item)
        items
  | Json_ast.Object members -> (
      check_duplicates ~base:path members;
      let hash_members =
        List.filter
          (fun (key, _) -> String.length key > 0 && key.[0] = '#')
          members
      in
      match hash_members with
      | [] ->
          let exact_two =
            List.length members = 2
            && List.mem_assoc "tag" members
            && List.mem_assoc "value" members
          in
          if exact_two then
            (* A variant payload is a value position only when the tag is a
               string; a non-string tag is the typed phase's malformed-variant
               refusal. *)
            match List.assoc_opt "tag" members with
            | Some (Json_ast.String _) ->
                walk_value ~descent ~path:(child path "value")
                  (List.assoc "value" members)
            | _ -> ()
          else
            List.iter
              (fun (key, value) ->
                walk_value ~descent ~path:(child path key) value)
              members
      | [ (key, value) ] -> (
          if List.length members > 1 then
            refuse 9 ~path
              "the # constructor %s at %s appears beside other object members"
              key path;
          match key with
          | "#bigint" -> (
              match value with
              | Json_ast.String text when is_decimal_text text -> ()
              | _ ->
                  refuse 10 ~path "#bigint at %s is not a decimal string" path)
          | "#tup" | "#set" -> (
              match value with
              | Json_ast.Array items ->
                  List.iteri
                    (fun i item ->
                      walk_value ~descent
                        ~path:(child path (string_of_int i))
                        item)
                    items
              | _ -> refuse 10 ~path "%s at %s is not an array" key path)
          | "#map" -> (
              match value with
              | Json_ast.Array entries ->
                  List.iteri
                    (fun i entry ->
                      match entry with
                      | Json_ast.Array [ k; v ] ->
                          walk_value ~descent
                            ~path:(child path (string_of_int i) ^ "/0")
                            k;
                          walk_value ~descent
                            ~path:(child path (string_of_int i) ^ "/1")
                            v
                      | _ ->
                          refuse 10 ~path
                            "#map entry at %s is not a two-element array" path)
                    entries
              | _ -> refuse 10 ~path "#map at %s is not an array" path)
          | "#unserializable" ->
              refuse 11 ~path "#unserializable value at %s" path
          | other -> refuse 9 ~path "unknown # constructor %s at %s" other path)
      | _ ->
          let names =
            String.concat ", " (List.map (fun (key, _) -> key) hash_members)
          in
          refuse 9 ~path "more than one # key at %s: %s" path names)

(* A conservative upper bound on the library's per-node decode cost. The
   library decodes a value at roughly half a microsecond per node on the
   reference machine; the projection allows twice that, so it refuses only a
   value that cannot finish inside the remaining deadline. The
   projection runs before the unbudgeted library call, which is what bounds
   the value decode by construction. *)
let decode_seconds_per_node = 1.0e-6

(** Refuse class 0 at the value-descent checkpoint when [nodes] cannot finish
    inside the remaining deadline. With no deadline the projection does not
    apply. *)
let check_value_budget ~now ~deadline_at ~nodes =
  match deadline_at with
  | None -> ()
  | Some at ->
      let remaining = at -. now () in
      if
        remaining <= 0.0
        || float_of_int nodes *. decode_seconds_per_node > remaining
      then refuse 0 "the deadline expired during the value descent"

(** True when [needle] occurs in [text]; an empty needle matches. *)
let contains_text text needle =
  let n = String.length needle and h = String.length text in
  let rec loop i =
    i + n <= h && (String.sub text i n = needle || loop (i + 1))
  in
  n = 0 || loop 0

type parsed = {
  sha256 : string;
  meta : trace_meta;
  vars : string list;
  state_items : Json_ast.t list;
  loop : int option;
  unknown_top_level_fields : string list;
  source_mismatch : bool;
  metas : Json_ast.t option array;
  lib_root : Itf.Json_ast.t;
}

(** Build a decode-stage refusal from its class, message, path and offset. *)
let refusal klass detail path offset =
  { stage = "decode"; klass; message = detail; path; offset }

(* One JSON path per diagnostic: the message keeps the path it names and the
   suffix carries it only when the message does not already embed it. *)

(** Build the refusal for a caught [Refuse], prefixing the stage and class and
    appending the byte offset, plus the JSON path unless the detail already
    names it. *)
let caught_refusal (klass, detail, path, offset) =
  let suffix =
    match path with
    | Some path when not (contains_text detail path) ->
        Printf.sprintf " at %s%s" path
          (match offset with
          | Some offset -> Printf.sprintf " (byte %d)" offset
          | None -> "")
    | Some _ -> (
        match offset with
        | Some offset -> Printf.sprintf " (byte %d)" offset
        | None -> "")
    | None -> (
        match offset with
        | Some offset -> Printf.sprintf " (byte %d)" offset
        | None -> "")
  in
  let message =
    if klass = 0 then Printf.sprintf "decode: %s%s" detail suffix
    else Printf.sprintf "decode: class %d: %s%s" klass detail suffix
  in
  refusal klass message path offset

(** Map a library parse error to the anchor's class 1 or class 14 wording. *)
let parse_error_refusal (error : Itf.Json.error) =
  let offset = error.Itf.Json.offset in
  match error.Itf.Json.kind with
  | Itf.Json.Invalid_utf8 ->
      refusal 14
        (Printf.sprintf "decode: class 14: invalid UTF-8 at byte %d" offset)
        None (Some offset)
  | Itf.Json.Trailing_data ->
      refusal 1
        (Printf.sprintf "decode: class 1: trailing data at byte %d" offset)
        None (Some offset)
  | Itf.Json.Max_depth ->
      refusal 0
        (Printf.sprintf
           "decode: the document nesting bound was exceeded at byte %d" offset)
        None (Some offset)
  | Itf.Json.Empty_document | Itf.Json.Truncated_input ->
      refusal 1
        (Printf.sprintf "decode: class 1: truncated JSON at byte %d" offset)
        None (Some offset)
  | _ ->
      refusal 1
        (Printf.sprintf "decode: class 1: not JSON at byte %d: %s" offset
           error.Itf.Json.message)
        None (Some offset)

let dedupe names =
  let seen = Hashtbl.create 16 in
  List.filter
    (fun name ->
      if Hashtbl.mem seen name then false
      else (
        Hashtbl.add seen name ();
        true))
    names

(* The structural phase. It parses the document through the library and runs
   the library's trace-structure pass over a shape-only copy of the tree. The
   copy keeps every state member name so duplicate detection still covers an
   ignored key, and replaces each state value with a boolean so the pass does
   not decode a value the consumer would leave unread. The anchor keeps the
   policy checks: the empty-state rule, the loop range, the non-empty params
   rule, the ordinal clauses and the strict-source rule. *)

(** Parse [raw] and apply every check that needs no declaration type. Returns
    the parsed trace, or [Error] with the first refusal. *)
let preparse_at ?spec_path ?(strict_source = false) ?deadline_at (raw : string)
    : (parsed, refusal) result =
  let sha256 = Sha256.hex raw in
  let error klass message path offset =
    Error (refusal klass message path offset)
  in
  if deadline_expired deadline_at then
    error 0 "decode: the deadline expired before the document parse" None None
  else
    match Itf.Json.parse raw with
    | Itf.Json.Refused parse_error -> Error (parse_error_refusal parse_error)
    | Itf.Json.Stopped _ ->
        error 0 "decode: the document read stopped before completion" None None
    | Itf.Json.Completed lib_root -> (
        try
          check_deadline deadline_at "after the document parse";
          let root = Lib.to_json lib_root in
          let trace =
            match Itf.Reader.decode_trace (Lib.shape_tree lib_root) with
            | Itf.Reader.Completed trace -> trace
            | Itf.Reader.Stopped _ ->
                refuse 0
                  "the trace read stopped before completion during the \
                   structure pass"
            | Itf.Reader.Refused refusal ->
                raise (Lib.refusal refusal ~root ~decls:[])
          in
          let members =
            match root with
            | Json_ast.Object members -> members
            | _ -> refuse 2 "top level is not an object"
          in
          if trace.Itf.Reader.states = [] then
            refuse 3 ~path:"states" "states is empty";
          let vars = dedupe trace.Itf.Reader.vars in
          let state_items =
            match List.assoc_opt "states" members with
            | Some (Json_ast.Array items) -> items
            | _ -> []
          in
          let meta =
            match trace.Itf.Reader.meta with
            | None -> empty_meta
            | Some node -> (
                match Lib.to_json node with
                | Json_ast.Object meta_members ->
                    {
                      format = string_option "format" meta_members;
                      source = string_option "source" meta_members;
                      status = string_option "status" meta_members;
                      description = string_option "description" meta_members;
                      timestamp = string_option "timestamp" meta_members;
                      source_type = non_string_type "source" meta_members;
                      status_type = non_string_type "status" meta_members;
                    }
                | _ -> empty_meta)
          in
          let state_count = List.length state_items in
          let loop =
            match trace.Itf.Reader.loop with
            | None -> None
            | Some text -> (
                match float_to_int (float_of_string text) with
                | Some value when value >= 0 && value < state_count ->
                    Some value
                | Some value ->
                    refuse 7 ~path:"loop"
                      "loop index %d is outside the state range [0, %d]" value
                      (state_count - 1)
                | None ->
                    refuse 7 ~path:"loop" "loop is outside the integer range")
          in
          (match trace.Itf.Reader.params with
          | None | Some [] -> ()
          | Some _ ->
              refuse 8 ~path:"params"
                "params must be an empty array; trace-level parameters have no \
                 evaluation channel in this version");
          if strict_source then
            begin match meta.source with
            | Some source -> (
                match spec_path with
                | Some path when source = path -> ()
                | Some path ->
                    refuse 0 ~path:"#meta/source"
                      "strict-source: #meta.source %s does not match the \
                       supplied specification path %s"
                      source path
                | None ->
                    refuse 0 ~path:"#meta/source"
                      "strict-source: #meta.source %s has no supplied \
                       specification path to match"
                      source)
            | None ->
                refuse 0 ~path:"#meta/source"
                  "strict-source: #meta.source is absent or not a string"
            end;
          let source_mismatch =
            match (meta.source, spec_path) with
            | Some source, Some path -> source <> path
            | _ -> false
          in
          let indices =
            Array.of_list
              (List.mapi
                 (fun i (state : Itf.Reader.state) ->
                   match state.index with
                   | None -> None
                   | Some text -> (
                       match float_to_int (float_of_string text) with
                       | Some value -> Some value
                       | None ->
                           refuse 6
                             ~path:(Printf.sprintf "states/%d/#meta" i)
                             "#meta.index at states/%d is outside the integer \
                              range"
                             i))
                 trace.Itf.Reader.states)
          in
          let any_index = Array.exists (fun value -> value <> None) indices in
          if any_index then
            Array.iteri
              (fun i value ->
                match value with
                | None ->
                    refuse 6
                      ~path:(Printf.sprintf "states/%d/#meta" i)
                      "state states/%d has no #meta.index while other states \
                       carry one"
                      i
                | Some index ->
                    if index <> i then
                      refuse 6
                        ~path:(Printf.sprintf "states/%d/#meta" i)
                        "#meta.index at states/%d is %d, expected the array \
                         position %d"
                        i index i)
              indices;
          let metas =
            Array.of_list
              (List.map
                 (fun (state : Itf.Reader.state) ->
                   Option.map Lib.to_json state.meta)
                 trace.Itf.Reader.states)
          in
          let unknown_top_level_fields =
            List.sort_uniq String.compare (List.map fst trace.Itf.Reader.extras)
          in
          Ok
            {
              sha256;
              meta;
              vars;
              state_items;
              loop;
              unknown_top_level_fields;
              source_mismatch;
              metas;
              lib_root;
            }
        with Refuse (klass, detail, path, offset) ->
          Error (caught_refusal (klass, detail, path, offset)))

(* The structural value pass: the declared names are readable from the IR
   before any type is resolved, so the type-independent refusals inside a
   declared value land at stage decode ahead of every resolution refusal. The
   anchor walks the declared values first, which carries the deadline and
   bounds the value size; the library then validates the value structure, and
   the refusals the declared type settles are suppressed. *)

(** Walk the declared [names]' values through every state of [parsed], then
    validate their structure through the library, returning [Error] with the
    first refusal. [now] is the clock the deadline is read from and [stats] the
    counters the pass records into. *)
let decode_structural_at ?deadline_at ?(now = Unix.gettimeofday)
    ?(stats = fresh_stats ()) ?(decls = []) ~names (parsed : parsed) :
    (unit, refusal) result =
  try
    let descent = { deadline_at; now; stats } in
    let first_node = stats.nodes in
    List.iteri
      (fun i item ->
        check_deadline ~now deadline_at "during the value descent";
        match item with
        | Json_ast.Object state_members ->
            List.iter
              (fun name ->
                match List.assoc_opt name state_members with
                | None -> ()
                | Some value ->
                    walk_value ~descent
                      ~path:(Printf.sprintf "states/%d/%s" i name)
                      value)
              names
        | _ -> ())
      parsed.state_items;
    check_deadline ~now deadline_at "during the value descent";
    check_value_budget ~now ~deadline_at ~nodes:(stats.nodes - first_node);
    let root = Lib.value_tree ~names parsed.lib_root in
    let root_json = Lib.to_json root in
    (match Itf.Reader.decode_trace root with
    | Itf.Reader.Completed _ -> ()
    | Itf.Reader.Stopped _ ->
        refuse 0
          "the trace read stopped before completion during the value validation"
    | Itf.Reader.Refused refusal ->
        if not (Lib.declared_type_settles refusal ~root:root_json ~decls) then
          raise (Lib.refusal refusal ~root:root_json ~decls));
    check_deadline ~now deadline_at "during the value descent";
    Ok ()
  with Refuse (klass, detail, path, offset) ->
    Error (caught_refusal (klass, detail, path, offset))

(* The typed value phase: declaration types direct every state value's
   normalisation and type check, and the declared set fixes the ignored-key
   report. It runs only after the declaration types exist. *)

(** Decode and type-check each declared variable's value in every state of
    [parsed] and return the trace, or [Error] with the first refusal. A
    duplicated IR table key is refused when every declaration type resolved. *)
let decode_typed_at ?deadline_at ?(now = Unix.gettimeofday)
    ?(stats = fresh_stats ()) ?(duplicates = []) ~decls (parsed : parsed) :
    (trace, refusal) result =
  try
    check_deadline ~now deadline_at "before the typed value phase";
    let unresolved_decl =
      List.exists
        (fun (_, ty) ->
          match ty with Ir_types.Unresolved _ -> true | _ -> false)
        decls
    in
    (match duplicates with
    | key :: _ when not unresolved_decl ->
        refuse 13
          "the IR table carries the key %s more than once; the entry is not \
           determined"
          key
    | _ -> ());
    let declared_names = List.map fst decls in
    let descent = { deadline_at; now; stats } in
    let states =
      List.mapi
        (fun i item ->
          check_deadline ~now deadline_at "during the typed descent";
          match item with
          | Json_ast.Object state_members ->
              let values =
                List.map
                  (fun (name, ty) ->
                    let path = Printf.sprintf "states/%d/%s" i name in
                    match List.assoc_opt name state_members with
                    | None ->
                        refuse 5 ~path
                          "declared variable %s is missing from state %d at \
                           states/%d/%s"
                          name i i name
                    | Some value_json ->
                        let value =
                          decode_value ~descent ~ty:(Some ty) ~path value_json
                        in
                        check_type ~descent ~ty ~path value;
                        (name, value))
                  decls
              in
              { index = i; values; meta = parsed.metas.(i) }
          | _ -> assert false)
        parsed.state_items
    in
    check_deadline ~now deadline_at "after the last state";
    let ignored_vars =
      List.sort_uniq String.compare
        (List.concat_map
           (function
             | Json_ast.Object state_members ->
                 List.filter_map
                   (fun (key, _) ->
                     if key = "#meta" || List.mem key declared_names then None
                     else Some key)
                   state_members
             | _ -> [])
           parsed.state_items)
    in
    Ok
      {
        meta = parsed.meta;
        vars = parsed.vars;
        states;
        loop = parsed.loop;
        params = [];
        unknown_top_level_fields = parsed.unknown_top_level_fields;
        ignored_vars;
        source_mismatch = parsed.source_mismatch;
        sha256 = parsed.sha256;
      }
  with Refuse (klass, detail, path, offset) ->
    Error (caught_refusal (klass, detail, path, offset))

(** [preparse_at] taking a remaining duration in seconds rather than an absolute
    deadline. *)
let preparse ?spec_path ?strict_source ?deadline raw =
  preparse_at ?spec_path ?strict_source
    ?deadline_at:(absolute_deadline deadline)
    raw

(** [decode_typed_at] taking a remaining duration in seconds rather than an
    absolute deadline. *)
let decode_typed ?deadline ?duplicates ~decls parsed =
  decode_typed_at
    ?deadline_at:(absolute_deadline deadline)
    ?duplicates ~decls parsed

(** [decode_structural_at] taking a remaining duration in seconds rather than an
    absolute deadline. *)
let decode_structural ?deadline ?decls ~names parsed =
  decode_structural_at
    ?deadline_at:(absolute_deadline deadline)
    ?decls ~names parsed

(** Run the structural, value and typed phases in order over [raw] and return
    the trace, or the first refusal. The value walk takes the declared names,
    falling back to the trace's own vars when [decls] is empty. *)
let decode ?spec_path ?strict_source ?deadline ?duplicates ~decls (raw : string)
    : (trace, refusal) result =
  let deadline_at = absolute_deadline deadline in
  match preparse_at ?spec_path ?strict_source ?deadline_at raw with
  | Error refusal -> Error refusal
  | Ok parsed -> (
      let names =
        match List.map fst decls with [] -> parsed.vars | names -> names
      in
      match decode_structural_at ?deadline_at ~decls ~names parsed with
      | Error refusal -> Error refusal
      | Ok () -> decode_typed_at ?deadline_at ?duplicates ~decls parsed)
