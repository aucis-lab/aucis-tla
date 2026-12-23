---------------------------- MODULE MutantCASPaxosLowestVote ----------------------------
(* Broken on purpose: a director builds on the vote with the lowest ballot    *)
(* among the promises, not the highest, and can drop a chosen value.          *)
EXTENDS CASPaxos
LowestVote(promises) ==
    LET lowest == CHOOSE promise \in promises :
                      \A other \in promises :
                          AtMost(promise.vote.ballot, other.vote.ballot)
    IN lowest.vote
=============================================================================
