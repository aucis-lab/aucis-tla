-------------------------------- MODULE Membership --------------------------------
(***************************************************************************)
(* Membership of the Aucis director cluster, kept by gossip.               *)
(*                                                                         *)
(* SYSTEM MODEL                                                            *)
(*                                                                         *)
(* A set Members of n members. A member runs as a sequence of processes,   *)
(* one per incarnation: a process that crashes never takes another step,   *)
(* and a restarted member is a new process with a higher incarnation. So   *)
(* each process is crash-stop, and the model is CAMP_n[...] with a bound   *)
(* on crashes and restarts.                                                *)
(*                                                                         *)
(* Channels are fair-lossy. A send may be lost, delayed or duplicated, but *)
(* between two correct processes some exchange eventually succeeds.        *)
(* Exchange(s, q) delivers s's current view to q in one step. Loss and     *)
(* delay are the step not being taken; duplication is harmless because     *)
(* merging is idempotent. A delayed, older view is not modelled: views     *)
(* only grow (MonotoneViews), so an older view carries less information.   *)
(*                                                                         *)
(* Process speeds and message delays are unknown. The failure detector     *)
(* below cannot be implemented in a purely asynchronous system; its        *)
(* liveness assumes eventual synchrony, which the model expresses as       *)
(* fairness plus a finite number of false suspicions.                      *)
(*                                                                         *)
(* ABSTRACTION                                                             *)
(*                                                                         *)
(* An eventually perfect failure detector, class <>P, that also agrees.    *)
(* Each process p_i outputs a set Suspected(p_i): the peers it does not    *)
(* see alive.                                                              *)
(*                                                                         *)
(*       p1                  p2                  p3                        *)
(*   +--------+          +--------+          +--------+                    *)
(*   |  <>P   |<-------->|  <>P   |<-------->|  <>P   |                    *)
(*   +--------+  gossip  +--------+  gossip  +--------+                    *)
(*       |                   |                   |                         *)
(*       v                   v                   v                         *)
(*   Suspected(p1)       Suspected(p2)       Suspected(p3)                 *)
(*                                                                         *)
(* As defined by Raynal, after Chandra and Toueg:                          *)
(*   - Strong completeness: eventually every crashed process is            *)
(*     permanently suspected by every correct process.                     *)
(*                                                                         *)
(*       p3   =======X crash                                               *)
(*       p1   {}     {}     {p3}   {p3}   {p3}   ...                       *)
(*       p2   {}     {}     {}     {p3}   {p3}   ...                       *)
(*                                 ^ from here on, always {p3}             *)
(*                                                                         *)
(*   - Eventual strong accuracy: eventually no correct process is          *)
(*     suspected by any correct process.                                   *)
(*                                                                         *)
(*       p2   === incarnation 1 ======+=== incarnation 2 =========         *)
(*                                    | Refute                             *)
(*       p1   {}     {p2}   {p2}      {p2}   {}     {}     ...             *)
(*                   ^ false                 ^ from here on, always {}     *)
(*                     suspicion                                           *)
(*                                                                         *)
(* And, beyond <>P:                                                        *)
(*   - Eventual agreement: eventually all correct processes have the       *)
(*     same view, including each other's current incarnation.              *)
(*                                                                         *)
(*       p1 view \                         p1 view \                       *)
(*       p2 view  > differ    ------>      p2 view  > equal                *)
(*       p3 view /                         p3 view /                       *)
(*                                                                         *)
(* A process is correct if it never crashes. In a finite model, the        *)
(* correct processes are those running once crashes have stopped.          *)
(* Gossip also spreads the highest ballot counter heard of, as a hint.     *)
(*                                                                         *)
(* Gossip is only ever a hint. Aucis never relies on it for safety: a      *)
(* director may act on it, but decides only through the state store.       *)
(*                                                                         *)
(*     gossip view  --- hint --->  director  --- decide --->  state store  *)
(*     (may be wrong for a while)                            (never wrong) *)
(*                                                                         *)
(* ALGORITHM                                                               *)
(*                                                                         *)
(* Each member keeps a view: for every member, an entry (incarnation,      *)
(* status) with status alive, suspect or dead. Entries are ordered: a      *)
(* higher incarnation is newer; for the same incarnation, dead is newer    *)
(* than suspect, which is newer than alive. Merging keeps the newer        *)
(* entry, so it is commutative, associative and idempotent.                *)
(*                                                                         *)
(*       (1, alive) < (1, suspect) < (1, dead) < (2, alive) < ...          *)
(*       \________ same incarnation _________/   higher incarnation wins   *)
(*                                                                         *)
(*   - Suspect: a process may suspect any member it sees alive. A false    *)
(*     suspicion, of a process that is running, is allowed but finite.     *)
(*   - DeclareDead: a suspected member may be declared dead.               *)
(*   - Refute: a process that learns it is suspected or dead rejoins with  *)
(*     a higher incarnation. It is then a new process.                     *)
(*   - Exchange: one process merges another's view into its own.           *)
(*   - Crash and Restart: a restart is a new process with a higher         *)
(*     incarnation, which knows nothing about the other members.           *)
(*                                                                         *)
(* PROPERTIES                                                              *)
(*                                                                         *)
(* Safety: NoFabrication, SelfCurrent and MonotoneViews.                   *)
(* Liveness: StrongCompleteness, EventualStrongAccuracy and                *)
(* EventualAgreement, under Fairness.                                      *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS Members,             \* member ids
          MaxIncarnation,      \* highest incarnation, a model bound
          MaxCrashes,          \* crashes allowed, a model bound
          MaxFalseSuspicions,  \* suspicions of a running process allowed
          MaxBallot            \* highest ballot counter, a model bound

\* Every crash, restart or false suspicion costs at most one incarnation.
ASSUME MaxIncarnation >= 1 + MaxCrashes + MaxFalseSuspicions

ALIVE   == "alive"
SUSPECT == "suspect"
DEAD    == "dead"
Statuses == {ALIVE, SUSPECT, DEAD}

Rank(status) == CASE status = ALIVE   -> 0
                  [] status = SUSPECT -> 1
                  [] status = DEAD    -> 2

Entry == [incarnation: 0..MaxIncarnation, status: Statuses]

\* candidate is strictly newer than current
Newer(candidate, current) ==
    \/ candidate.incarnation > current.incarnation
    \/ /\ candidate.incarnation = current.incarnation
       /\ Rank(candidate.status) > Rank(current.status)

AtLeast(candidate, current) == candidate = current \/ Newer(candidate, current)

MergeEntry(local, received) == IF Newer(received, local) THEN received ELSE local

Merge(localView, receivedView) ==
    [peer \in Members |-> MergeEntry(localView[peer], receivedView[peer])]

Max(first, second) == IF first >= second THEN first ELSE second

VARIABLES running,          \* members whose current process is running
          incarnation,      \* incarnation[member]: the incarnation of its current process
          view,             \* view[member][peer]: what member's process knows about peer
          highestBallot,    \* highestBallot[member]: highest ballot counter it has heard of
          crashes,          \* crashes so far
          falseSuspicions   \* false suspicions so far

vars == <<running, incarnation, view, highestBallot, crashes, falseSuspicions>>

TypeOK == /\ running \subseteq Members
          /\ incarnation \in [Members -> 1..MaxIncarnation]
          /\ view \in [Members -> [Members -> Entry]]
          /\ highestBallot \in [Members -> 0..MaxBallot]
          /\ crashes \in 0..MaxCrashes
          /\ falseSuspicions \in 0..MaxFalseSuspicions

Init == /\ running = Members
        /\ incarnation = [member \in Members |-> 1]
        /\ view = [member \in Members |->
                     [peer \in Members |-> [incarnation |-> 1, status |-> ALIVE]]]
        /\ highestBallot = [member \in Members |-> 0]
        /\ crashes = 0
        /\ falseSuspicions = 0

-----------------------------------------------------------------------------
(* Actions *)

\* A suspicion is false if the process of peer that member knows about is still running.
IsFalseSuspicion(member, peer) ==
    /\ peer \in running
    /\ view[member][peer].incarnation = incarnation[peer]

Suspect(member, peer) ==
    /\ member \in running
    /\ peer # member
    /\ view[member][peer].status = ALIVE
    /\ IsFalseSuspicion(member, peer) => falseSuspicions < MaxFalseSuspicions
    /\ falseSuspicions' = IF IsFalseSuspicion(member, peer)
                          THEN falseSuspicions + 1
                          ELSE falseSuspicions
    /\ view' = [view EXCEPT ![member][peer].status = SUSPECT]
    /\ UNCHANGED <<running, incarnation, highestBallot, crashes>>

\* A suspicion that is true: the known process of peer has crashed or was replaced.
SuspectAccurately(member, peer) ==
    Suspect(member, peer) /\ ~IsFalseSuspicion(member, peer)

DeclareDead(member, peer) ==
    /\ member \in running
    /\ view[member][peer].status = SUSPECT
    /\ view' = [view EXCEPT ![member][peer].status = DEAD]
    /\ UNCHANGED <<running, incarnation, highestBallot, crashes, falseSuspicions>>

Refute(member) ==
    /\ member \in running
    /\ view[member][member].status # ALIVE
    /\ incarnation[member] < MaxIncarnation
    /\ incarnation' = [incarnation EXCEPT ![member] = @ + 1]
    /\ view' = [view EXCEPT ![member][member] =
                  [incarnation |-> incarnation[member] + 1, status |-> ALIVE]]
    /\ UNCHANGED <<running, highestBallot, crashes, falseSuspicions>>

Exchange(sender, receiver) ==
    /\ sender \in running
    /\ receiver \in running
    /\ sender # receiver
    /\ view' = [view EXCEPT ![receiver] = Merge(view[receiver], view[sender])]
    /\ highestBallot' = [highestBallot EXCEPT
                           ![receiver] = Max(highestBallot[receiver], highestBallot[sender])]
    /\ UNCHANGED <<running, incarnation, crashes, falseSuspicions>>

RaiseBallot(member) ==
    /\ member \in running
    /\ highestBallot[member] < MaxBallot
    /\ highestBallot' = [highestBallot EXCEPT ![member] = @ + 1]
    /\ UNCHANGED <<running, incarnation, view, crashes, falseSuspicions>>

Crash(member) ==
    /\ member \in running
    /\ crashes < MaxCrashes
    /\ running' = running \ {member}
    /\ crashes' = crashes + 1
    /\ UNCHANGED <<incarnation, view, highestBallot, falseSuspicions>>

Restart(member) ==
    /\ member \notin running
    /\ incarnation[member] < MaxIncarnation
    /\ running' = running \cup {member}
    /\ incarnation' = [incarnation EXCEPT ![member] = @ + 1]
    /\ view' = [view EXCEPT ![member] =
                  [peer \in Members |->
                     IF peer = member
                     THEN [incarnation |-> incarnation[member] + 1, status |-> ALIVE]
                     ELSE [incarnation |-> 0, status |-> ALIVE]]]
    /\ highestBallot' = [highestBallot EXCEPT ![member] = 0]
    /\ UNCHANGED <<crashes, falseSuspicions>>

Next == \/ \E member, peer \in Members :
              \/ Suspect(member, peer)
              \/ DeclareDead(member, peer)
              \/ Exchange(member, peer)
        \/ \E member \in Members :
              \/ Refute(member)
              \/ RaiseBallot(member)
              \/ Crash(member)
              \/ Restart(member)

(* Fair-lossy channels and eventual synchrony: between running processes,  *)
(* exchanges keep happening; crashed processes are eventually suspected;   *)
(* suspicions are eventually settled; suspected processes eventually refute.*)
Fairness == /\ \A member, peer \in Members :
                  /\ WF_vars(Exchange(member, peer))
                  /\ WF_vars(SuspectAccurately(member, peer))
                  /\ WF_vars(DeclareDead(member, peer))
            /\ \A member \in Members : WF_vars(Refute(member))

Spec == Init /\ [][Next]_vars /\ Fairness

-----------------------------------------------------------------------------
(* Safety *)

\* Nobody knows of an incarnation that has not started.
NoFabrication == \A member, peer \in Members :
                   view[member][peer].incarnation <= incarnation[peer]

\* A running process knows its own incarnation.
SelfCurrent == \A member \in running :
                 view[member][member].incarnation = incarnation[member]

\* Within one process, knowledge only grows: no entry goes back to an older one.
MonotoneViews ==
    [][\A member, peer \in Members :
          (/\ member \in running
           /\ member \in running'
           /\ incarnation'[member] = incarnation[member])
            => AtLeast(view'[member][peer], view[member][peer])]_vars

-----------------------------------------------------------------------------
(* Liveness: the failure detector properties *)

\* The output of the failure detector at member: the peers it does not see alive.
Suspected(member) == {peer \in Members : view[member][peer].status # ALIVE}

\* The correct processes, once crashes have stopped.
Correct == running

StrongCompleteness ==
    <>[](\A member \in Correct : (Members \ running) \subseteq Suspected(member))

EventualStrongAccuracy ==
    <>[](\A member \in Correct : Correct \cap Suspected(member) = {})

EventualAgreement ==
    <>[](/\ \A member, other \in Correct : view[member] = view[other]
         /\ \A member, other \in Correct : highestBallot[member] = highestBallot[other])
=============================================================================
