(* Corpus fetch cases: the external corpus contract (requirements R37). The
   script is exercised against a scratch corpus repository, so the suite never
   needs the network. Licence: AGPL-3.0-or-later; see README.md. *)

let read = Corpus_support.read_file

let write path text =
  let channel = open_out_bin path in
  output_string channel text;
  close_out channel

let rec mkdir_p path =
  if path <> "/" && path <> "." && not (Sys.file_exists path) then begin
    mkdir_p (Filename.dirname path);
    Unix.mkdir path 0o755
  end

let temp_dir () =
  let path = Filename.temp_file "quint-checktrace-fetch" "" in
  Sys.remove path;
  Unix.mkdir path 0o700;
  path

let contains = Corpus_support.contains_sub

(* Run [command] through /bin/sh in [cwd] with [env] exports; return the
   combined output and exit status. *)
let sh ?(env = []) command =
  let prefix = List.concat_map (fun (k, v) -> [ k ^ "=" ^ v ]) env in
  Proc.run_combined ~timeout:120.0
    (Array.of_list ([ "/usr/bin/env" ] @ prefix @ [ "/bin/sh"; "-c"; command ]))

let git ~cwd args =
  Proc.run_combined ~timeout:120.0
    (Array.of_list
       ([
          "git";
          "-C";
          cwd;
          "-c";
          "user.email=test@example.com";
          "-c";
          "user.name=test";
        ]
       @ args))

let expect_ok label capture =
  Alcotest.(check bool)
    (label ^ ": exit 0: " ^ capture.Proc.output)
    true
    (capture.Proc.status = Some 0)

let expect_failure label capture tokens =
  Alcotest.(check bool)
    (label ^ ": non-zero exit")
    true
    (match capture.Proc.status with Some 0 -> false | _ -> true);
  List.iter
    (fun token ->
      Alcotest.(check bool)
        (Printf.sprintf "%s: output carries %S" label token)
        true
        (contains capture.Proc.output token))
    tokens

type upstream = {
  work : string;
  repo : string;
  manifest : string;
  target : string;
  cache : string;
  pin : string;
}

(* A scratch upstream corpus with two entries and matching provenance rows.
   The manifest names real/a.qnt twice, so the fetch must deduplicate it. *)
let upstream () =
  let work = temp_dir () in
  write (Filename.concat work ".gitignore") ".corpus/\n.corpus-cache/\n";
  ignore (git ~cwd:work [ "init"; "-q" ]);
  let repo = Filename.concat work "upstream" in
  mkdir_p (Filename.concat repo "corpus/real");
  ignore (git ~cwd:repo [ "init"; "-q" ]);
  let a = "module A {\n  var count: int\n}\n" in
  let b = "module B {\n  var count: int\n}\n" in
  write (Filename.concat repo "corpus/real/a.qnt") a;
  write (Filename.concat repo "corpus/real/b.qnt") b;
  let row path text =
    Printf.sprintf
      "| %s | https://example.invalid | example | 00000000 | AGPL-3.0-or-later \
       | LICENSE | first-party | model | yes | yes | 0.34.0 | parse+typecheck \
       | `%s` |\n"
      path (Sha256.hex text)
  in
  write
    (Filename.concat repo "corpus/PROVENANCE.md")
    ("# Provenance\n\n\
      | path | origin_url | repo | commit | licence | licence_source | \
      first_party_third_party | model | standalone | q33_1_valid | min_quint | \
      min_quint_gate | sha256 |\n\
      |---|---|---|---|---|---|---|---|---|---|---|---|---|\n"
   ^ row "real/a.qnt" a ^ row "real/b.qnt" b);
  ignore (git ~cwd:repo [ "add"; "-A" ]);
  ignore (git ~cwd:repo [ "commit"; "-q"; "-m"; "corpus" ]);
  let pin_capture = git ~cwd:repo [ "rev-parse"; "HEAD" ] in
  let pin = String.trim pin_capture.Proc.output in
  let manifest = Filename.concat work "manifest.json" in
  write manifest
    "[{\"path\":\"real/a.qnt\",\"main\":\"A\",\"invariants\":[{\"name\":\"p\",\"status\":\"derive\"}]},{\"path\":\"real/a.qnt\",\"main\":\"A\",\"invariants\":[{\"name\":\"q\",\"status\":\"derive\"}]},{\"path\":\"real/b.qnt\",\"main\":\"B\",\"invariants\":[{\"name\":\"p\",\"status\":\"derive\"}]}]";
  let target = Filename.concat work ".corpus" in
  let cache = Filename.concat work ".corpus-cache" in
  { work; repo; manifest; target; cache; pin }

(* The external tools the fetch script needs at test time, resolved from the
   current environment. The hermetic PATH keeps the no-user-PATH-leakage
   intent, without the Linux assumption that every tool lives in /usr/bin or
   /bin. *)
let script_tools =
  [
    "sh";
    "git";
    "tar";
    "grep";
    "sort";
    "cut";
    "tr";
    "cp";
    "rm";
    "mkdir";
    "mktemp";
    "dirname";
  ]

(* A missing SHA-256 tool is not a resolution failure: the script owns the
   three-way chain and fails with a named message, which the suite asserts. *)
let fetch_environment () =
  let path = Option.value (Sys.getenv_opt "PATH") ~default:"" in
  Corpus_support.hermetic_path ~path ~needs:script_tools
    ~any_of:[ "sha256sum"; "shasum"; "sha256" ]

(* A platform that lacks a tool the script needs skips the dependent cells;
   the reason names the first missing tool. *)
let fetch_reason missing =
  Printf.sprintf "no %s on PATH; the fetch script needs it" missing

let fetch_path () =
  match fetch_environment () with
  | Ok value -> value
  | Error missing ->
      Alcotest.failf "fetch test environment: %s" (fetch_reason missing)

let fetch_env upstream pin repo manifest target =
  [
    ("PATH", fetch_path ());
    ("QUINT_CORPUS_REPO", repo);
    ("QUINT_CORPUS_PIN", pin);
    ("QUINT_CORPUS_MANIFEST", manifest);
    ("QUINT_CORPUS_DIR", target);
    ("QUINT_CORPUS_CACHE", upstream.cache);
  ]

let absolute path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

let script () = absolute (Corpus_support.repo_file "scripts/fetch-corpus.sh")

let run_fetch ?pin upstream ~repo ~manifest ~target =
  let pin = match pin with Some pin -> pin | None -> upstream.pin in
  sh
    ~env:(fetch_env upstream pin repo manifest target)
    (Printf.sprintf "cd %s && sh %s"
       (Filename.quote upstream.work)
       (Filename.quote (script ())))

let test_materialises_and_deduplicates () =
  let upstream = upstream () in
  let capture =
    run_fetch upstream ~repo:upstream.repo ~manifest:upstream.manifest
      ~target:upstream.target
  in
  expect_ok "materialise" capture;
  Alcotest.(check bool)
    "two files materialised" true
    (Sys.file_exists (Filename.concat upstream.target "real/a.qnt")
    && Sys.file_exists (Filename.concat upstream.target "real/b.qnt"))

let test_offline_second_run () =
  let upstream = upstream () in
  ignore
    (run_fetch upstream ~repo:upstream.repo ~manifest:upstream.manifest
       ~target:upstream.target);
  let second =
    run_fetch upstream ~repo:"/nonexistent/quint-corpus"
      ~manifest:upstream.manifest ~target:upstream.target
  in
  expect_ok "offline second run" second

let test_mutated_byte () =
  let upstream = upstream () in
  write
    (Filename.concat upstream.repo "corpus/real/a.qnt")
    "module A {\n  var x: int\n}\n";
  ignore (git ~cwd:upstream.repo [ "add"; "-A" ]);
  ignore (git ~cwd:upstream.repo [ "commit"; "-q"; "-m"; "mutate" ]);
  let pin =
    String.trim (git ~cwd:upstream.repo [ "rev-parse"; "HEAD" ]).Proc.output
  in
  let capture =
    run_fetch ~pin upstream ~repo:upstream.repo ~manifest:upstream.manifest
      ~target:upstream.target
  in
  expect_failure "mutated byte" capture [ "real/a.qnt"; "does not match" ]

let test_absent_manifest_path () =
  let upstream = upstream () in
  write upstream.manifest
    "[{\"path\":\"real/absent.qnt\",\"main\":\"X\",\"invariants\":[]}]";
  let capture =
    run_fetch upstream ~repo:upstream.repo ~manifest:upstream.manifest
      ~target:upstream.target
  in
  expect_failure "absent path" capture
    [ "real/absent.qnt"; "absent from the corpus" ]

let test_absent_provenance_row () =
  let upstream = upstream () in
  write (Filename.concat upstream.repo "corpus/real/c.qnt") "module C {\n}\n";
  ignore (git ~cwd:upstream.repo [ "add"; "-A" ]);
  ignore (git ~cwd:upstream.repo [ "commit"; "-q"; "-m"; "c" ]);
  let pin =
    String.trim (git ~cwd:upstream.repo [ "rev-parse"; "HEAD" ]).Proc.output
  in
  write upstream.manifest
    "[{\"path\":\"real/c.qnt\",\"main\":\"C\",\"invariants\":[]}]";
  let capture =
    run_fetch ~pin upstream ~repo:upstream.repo ~manifest:upstream.manifest
      ~target:upstream.target
  in
  expect_failure "absent provenance row" capture
    [ "real/c.qnt"; "absent from PROVENANCE.md" ]

let test_non_gitignored_target () =
  let upstream = upstream () in
  let outside = Filename.concat upstream.work "corpus-out" in
  let capture =
    run_fetch upstream ~repo:upstream.repo ~manifest:upstream.manifest
      ~target:outside
  in
  expect_failure "non-gitignored target" capture [ "not gitignored" ]

let test_gate_absent_corpus () =
  let missing = Filename.concat (temp_dir ()) "absent" in
  let program = Gate_cases.binary () in
  let program =
    if Filename.is_relative program then Filename.concat (Sys.getcwd ()) program
    else program
  in
  let capture =
    Proc.run_combined ~timeout:60.0
      [|
        program;
        "--gate";
        missing;
        Corpus_support.repo_file "test/corpus/manifest.json";
        absolute (Corpus_support.repo_file "fixtures/hand-verified");
      |]
  in
  Alcotest.(check bool) "exit 2" true (capture.Proc.status = Some 2);
  List.iter
    (fun token ->
      Alcotest.(check bool)
        (Printf.sprintf "output carries %S" token)
        true
        (contains capture.Proc.output token))
    [ "is absent"; "scripts/fetch-corpus.sh" ]

(* A7: the gate's third argument resolves to fixtures/hand-verified, and the
   removed in-repository corpus paths are absent. *)
let test_removed_corpus_paths () =
  let root = Corpus_support.repo_file "." in
  List.iter
    (fun path ->
      Alcotest.(check bool)
        (path ^ " is absent") false
        (Sys.file_exists (Filename.concat root path)))
    [ "test/corpus/corpus"; "test/corpus/hand-verified" ];
  Alcotest.(check bool)
    "fixtures/hand-verified is present" true
    (Sys.file_exists (Filename.concat root "fixtures/hand-verified"))

(* The tool resolution: a missing tool is a named failure, and a resolved
   PATH provides every tool the script needs. *)
let test_script_tool_resolution () =
  (match
     Corpus_support.hermetic_path ~path:"/nonexistent" ~needs:[ "sh" ]
       ~any_of:[ "sha256sum" ]
   with
  | Error missing ->
      Alcotest.(check string) "names the missing tool" "sh" missing
  | Ok resolved -> Alcotest.fail ("resolved a PATH with no sh: " ^ resolved));
  let resolved = fetch_path () in
  let provides name =
    match Corpus_support.tool_dir ~path:resolved name with
    | Some _ -> true
    | None -> false
  in
  List.iter
    (fun name ->
      Alcotest.(check bool)
        (name ^ " is on the hermetic PATH")
        true (provides name))
    script_tools

(* The cells that execute the fetch script need its external tools. When a
   tool is absent the suite skips those cells with a named reason, the same
   shape as the other tool-dependent suites, and still runs the cells that
   never execute the script. *)
let dependent_suite =
  [
    Alcotest.test_case "script tool resolution" `Quick
      test_script_tool_resolution;
    Alcotest.test_case "materialises and deduplicates" `Quick
      test_materialises_and_deduplicates;
    Alcotest.test_case "offline second run" `Quick test_offline_second_run;
    Alcotest.test_case "mutated byte" `Quick test_mutated_byte;
    Alcotest.test_case "absent manifest path" `Quick test_absent_manifest_path;
    Alcotest.test_case "absent provenance row" `Quick test_absent_provenance_row;
    Alcotest.test_case "non-gitignored target" `Quick test_non_gitignored_target;
  ]

let independent_suite =
  [
    Alcotest.test_case "gate refuses an absent corpus" `Quick
      test_gate_absent_corpus;
    Alcotest.test_case "removed corpus paths" `Quick test_removed_corpus_paths;
  ]

let suite =
  match fetch_environment () with
  | Ok _ -> dependent_suite @ independent_suite
  | Error missing ->
      ignore (Corpus_support.skip_suite "fetch" (fetch_reason missing));
      independent_suite
