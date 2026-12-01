[@@@ocaml.text "/*"]

(** Copyright 2026, Phill Clarke *)

(** SPDX-License-Identifier: AGPL-3.0-or-later *)

[@@@ocaml.text "/*"]

(* The product version, used by the banner and the machine report.
   Licence: AGPL-3.0-or-later; see README.md. *)

(** The product version string, reported by the banner. *)
let number = "0.3.0"

(** The banner line naming the product and its version. *)
let banner = "quint-checktrace " ^ number
