(lang dune 3.17)
(name quint-checktrace)
(version 0.2.6)
(generate_opam_files true)

(package
 (name quint-checktrace)
 (synopsis "Trace-to-specification conformance for Quint")
 (description
  "Checks recorded execution traces against a Quint specification's invariants, with a digest-pinned evaluator and a CI gate")
 (depends ocaml dune (itf-ocaml (>= 0.2.0)) cmdliner (alcotest :with-test)
  (qcheck :with-test))
 (authors "Phill Clarke <phill@mimosadev.org>")
 (maintainers "Phill Clarke <phill@mimosadev.org>")
 (license "AGPL-3.0-or-later")
 (homepage "https://github.com/Mimosa-Grove/quint-checktrace")
 (bug_reports "https://github.com/Mimosa-Grove/quint-checktrace/issues")
 (source (github Mimosa-Grove/quint-checktrace)))
