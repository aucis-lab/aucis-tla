---------------------------- MODULE MutantCASPaxosApplyTwice ----------------------------
(* Broken on purpose: a change is not a compare-and-set, so a second round    *)
(* for the same change applies it again.                                      *)
EXTENDS CASPaxos
AlwaysAppend(change, value) == Append(value, change)
=============================================================================
