(* Child-process redirect target. The harness silences a child's standard
   output and standard error. Native Windows has no /dev/null, so the target
   is a temporary file, which every platform can open. Licence:
   AGPL-3.0-or-later; see README.md. *)

type t = { path : string; descriptor : Unix.file_descr }

let open_sink () =
  let path =
    try Filename.temp_file "quint-checktrace-sink" ".out"
    with Sys_error message ->
      failwith ("cannot create a temporary child-output file: " ^ message)
  in
  match
    try Ok (Unix.openfile path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600)
    with Unix.Unix_error (error, _, _) -> Error error
  with
  | Ok descriptor -> { path; descriptor }
  | Error error ->
      (try Sys.remove path with Sys_error _ -> ());
      failwith
        (Printf.sprintf "cannot open the temporary child-output file %s: %s"
           path (Unix.error_message error))

let close_sink sink =
  (try Unix.close sink.descriptor with Unix.Unix_error _ -> ());
  try Sys.remove sink.path with Sys_error _ -> ()
