---------------------------- MODULE MutantCASPaxosWipedAcceptor ----------------------------
(* Broken on purpose: an acceptor loses its disk and comes back as the same   *)
(* acceptor, so a majority can answer without knowing the chosen value.       *)
EXTENDS CASPaxos
Wipe(acceptor) ==
    /\ promised' = [promised EXCEPT ![acceptor] = NoBallot]
    /\ accepted' = [accepted EXCEPT ![acceptor] = NoVote]
    /\ UNCHANGED <<messages, counter, round, submitted, replies,
                   repliedBefore, votes>>
SpecWithWipe ==
    Init /\ [][Next \/ \E acceptor \in Directors : Wipe(acceptor)]_vars
=============================================================================
