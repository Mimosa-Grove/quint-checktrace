(* Whether this platform can execute an extension-less file that carries a
   shebang. Windows cannot: the child fails with "Exec format error". A suite
   that drives a stub binary probes once and skips where the probe fails.
   Licence: AGPL-3.0-or-later; see README.md. *)

let reason () = "this platform cannot execute an extension-less stub file"

let probe () =
  let directory = Filename.temp_file "quint-checktrace-exec-probe" "" in
  Sys.remove directory;
  Unix.mkdir directory 0o700;
  let stub = Filename.concat directory "stub" in
  let channel = open_out stub in
  output_string channel "#!/bin/sh\nexit 0\n";
  close_out channel;
  Unix.chmod stub 0o755;
  let sink = Child_sink.open_sink () in
  let executed =
    try
      let pid =
        Unix.create_process stub [| stub |] Unix.stdin
          sink.Child_sink.descriptor sink.Child_sink.descriptor
      in
      let _, status = Unix.waitpid [] pid in
      status = Unix.WEXITED 0
    with Unix.Unix_error _ -> false
  in
  Child_sink.close_sink sink;
  (try Sys.remove stub with Sys_error _ -> ());
  (try Unix.rmdir directory with Unix.Unix_error _ -> ());
  executed

(* QUINT_CHECKTRACE_STUB_EXEC=off selects the unsupported branch, which makes
   the skip path testable on a platform that runs the probe. *)
let supported () =
  match Sys.getenv_opt "QUINT_CHECKTRACE_STUB_EXEC" with
  | Some "off" -> false
  | _ -> probe ()
