---------------------------- MODULE MutantCASPaxosReplyEarly ----------------------------
(* Broken on purpose: a director replies after one accept, not a majority,    *)
(* so a client can be told of a change that a later round never sees.         *)
EXTENDS CASPaxos
ReplyAfterOneAccept(director) ==
    LET current == round[director]
    IN /\ current.phase = ACCEPT
       /\ \E acceptor \in Directors :
            [type |-> "accepted", from |-> acceptor,
             ballot |-> current.ballot, value |-> current.value] \in messages
       /\ replies' = [replies EXCEPT ![current.change] = @ \cup {current.value}]
       /\ round' = [round EXCEPT ![director] = NoRound]
       /\ UNCHANGED <<messages, promised, accepted, counter, submitted,
                      repliedBefore, votes>>
=============================================================================
