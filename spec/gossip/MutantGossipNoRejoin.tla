---------------------------- MODULE MutantGossipNoRejoin ----------------------------
(* Broken on purpose: a process declared dead does not rejoin, so a running   *)
(* server can stay dead in everyone's view.                                   *)
EXTENDS Gossip
RefuteSuspectOnly(s) == /\ view[s][s].status = SUSPECT
                        /\ Refute(s)
=============================================================================
