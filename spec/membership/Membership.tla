-------------------------------- MODULE Membership --------------------------------
(***************************************************************************)
(* Membership of the Aucis director cluster, kept by gossip.                       *)
(*                                                                         *)
(* SYSTEM MODEL                                                            *)
(*                                                                         *)
(* A set Members of n members. A member runs as a sequence of processes,   *)
(* one per incarnation: a process that crashes never takes another step,  *)
(* and a restarted member is a new process with a higher incarnation. So  *)
(* each process is crash-stop, and the model is CAMP_n[...] with a bound   *)
(* on crashes and restarts.                                                *)
(*                                                                         *)
(* Channels are fair-lossy. A send may be lost, delayed or duplicated, but *)
(* between two correct processes some exchange eventually succeeds.       *)
(* Exchange(s, q) delivers s's current view to q in one step. Loss and    *)
(* delay are the step not being taken; duplication is harmless because    *)
(* merging is idempotent. A delayed, older view is not modelled: views    *)
(* only grow (MonotoneViews), so an older view carries less information.  *)
(*                                                                         *)
(* Process speeds and message delays are unknown. The failure detector    *)
(* below cannot be implemented in a purely asynchronous system; its       *)
(* liveness assumes eventual synchrony, which the model expresses as      *)
(* fairness plus a finite number of false suspicions.                     *)
(*                                                                         *)
(* ABSTRACTION                                                             *)
(*                                                                         *)
(* An eventually perfect failure detector, class <>P, that also agrees.   *)
(* After some time, for every correct process p and every member q:       *)
(*   - Strong completeness: if q is crashed, p sees q as dead.            *)
(*   - Eventual strong accuracy: if q is up, p sees q's current           *)
(*     incarnation as alive.                                              *)
(*   - Agreement: all correct processes have the same view.               *)
(* Gossip also spreads the highest ballot counter heard of, as a hint.    *)
(*                                                                         *)
(* Gossip is only ever a hint. Aucis never relies on it for safety: a     *)
(* director may act on it, but decides only through the state store.      *)
(*                                                                         *)
(* ALGORITHM                                                               *)
(*                                                                         *)
(* Each member keeps a view: for every member, an entry (incarnation,     *)
(* status) with status alive, suspect or dead. Entries are ordered: a     *)
(* higher incarnation is newer; for the same incarnation, dead is newer   *)
(* than suspect, which is newer than alive. Merging keeps the newer       *)
(* entry, so it is commutative, associative and idempotent.               *)
(*   - Suspect: a process may suspect any member it sees alive. A false   *)
(*     suspicion, of a process that is running, is allowed but finite.   *)
(*   - DeclareDead: a suspected member may be declared dead.              *)
(*   - Refute: a process that learns it is suspected or dead rejoins with *)
(*     a higher incarnation. It is then a new process.                    *)
(*   - Exchange: one process merges another's view into its own.          *)
(*   - Crash and Restart: a restart is a new process with a higher        *)
(*     incarnation, which knows nothing about the other members.          *)
(*                                                                         *)
(* PROPERTIES                                                              *)
(*                                                                         *)
(* Safety: NoFabrication, SelfCurrent and MonotoneViews.                  *)
(* Liveness: Convergence, under Fairness.                                 *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS Members,             \* member ids
          MaxInc,              \* highest incarnation, a model bound
          MaxCrashes,          \* crashes allowed, a model bound
          MaxFalseSuspicions,  \* suspicions of a running process allowed
          MaxBallot            \* highest ballot counter, a model bound

\* Every crash, restart or false suspicion costs at most one incarnation.
ASSUME MaxInc >= 1 + MaxCrashes + MaxFalseSuspicions

ALIVE   == "alive"
SUSPECT == "suspect"
DEAD    == "dead"
Statuses == {ALIVE, SUSPECT, DEAD}

Rank(st) == CASE st = ALIVE   -> 0
              [] st = SUSPECT -> 1
              [] st = DEAD    -> 2

Entry == [inc: 0..MaxInc, status: Statuses]

\* a is strictly newer than b
Newer(a, b) == \/ a.inc > b.inc
               \/ a.inc = b.inc /\ Rank(a.status) > Rank(b.status)

AtLeast(a, b) == a = b \/ Newer(a, b)

MergeEntry(a, b) == IF Newer(b, a) THEN b ELSE a

Merge(v, w) == [q \in Members |-> MergeEntry(v[q], w[q])]

Max(a, b) == IF a >= b THEN a ELSE b

VARIABLES up,          \* members whose current process is running
          inc,         \* inc[s]: the incarnation of s's current process
          view,        \* view[s][q]: what s's process knows about q
          ballot,      \* ballot[s]: highest ballot counter s has heard of
          crashes,     \* crashes so far
          falseSusp    \* false suspicions so far

vars == <<up, inc, view, ballot, crashes, falseSusp>>

TypeOK == /\ up \subseteq Members
          /\ inc \in [Members -> 1..MaxInc]
          /\ view \in [Members -> [Members -> Entry]]
          /\ ballot \in [Members -> 0..MaxBallot]
          /\ crashes \in 0..MaxCrashes
          /\ falseSusp \in 0..MaxFalseSuspicions

Init == /\ up = Members
        /\ inc = [s \in Members |-> 1]
        /\ view = [s \in Members |-> [q \in Members |-> [inc |-> 1, status |-> ALIVE]]]
        /\ ballot = [s \in Members |-> 0]
        /\ crashes = 0
        /\ falseSusp = 0

-----------------------------------------------------------------------------
(* Actions *)

\* A suspicion is false if q's process that s knows about is still running.
IsFalseSuspicion(s, q) == q \in up /\ view[s][q].inc = inc[q]

Suspect(s, q) == /\ s \in up
                 /\ q # s
                 /\ view[s][q].status = ALIVE
                 /\ IsFalseSuspicion(s, q) => falseSusp < MaxFalseSuspicions
                 /\ falseSusp' = IF IsFalseSuspicion(s, q) THEN falseSusp + 1 ELSE falseSusp
                 /\ view' = [view EXCEPT ![s][q].status = SUSPECT]
                 /\ UNCHANGED <<up, inc, ballot, crashes>>

\* A suspicion that is true: q's known process has crashed or was replaced.
SuspectAccurately(s, q) == Suspect(s, q) /\ ~IsFalseSuspicion(s, q)

DeclareDead(s, q) == /\ s \in up
                     /\ view[s][q].status = SUSPECT
                     /\ view' = [view EXCEPT ![s][q].status = DEAD]
                     /\ UNCHANGED <<up, inc, ballot, crashes, falseSusp>>

Refute(s) == /\ s \in up
             /\ view[s][s].status # ALIVE
             /\ inc[s] < MaxInc
             /\ inc' = [inc EXCEPT ![s] = @ + 1]
             /\ view' = [view EXCEPT ![s][s] = [inc |-> inc[s] + 1, status |-> ALIVE]]
             /\ UNCHANGED <<up, ballot, crashes, falseSusp>>

Exchange(s, q) == /\ s \in up
                  /\ q \in up
                  /\ s # q
                  /\ view' = [view EXCEPT ![q] = Merge(view[q], view[s])]
                  /\ ballot' = [ballot EXCEPT ![q] = Max(ballot[q], ballot[s])]
                  /\ UNCHANGED <<up, inc, crashes, falseSusp>>

RaiseBallot(s) == /\ s \in up
                  /\ ballot[s] < MaxBallot
                  /\ ballot' = [ballot EXCEPT ![s] = @ + 1]
                  /\ UNCHANGED <<up, inc, view, crashes, falseSusp>>

Crash(s) == /\ s \in up
            /\ crashes < MaxCrashes
            /\ up' = up \ {s}
            /\ crashes' = crashes + 1
            /\ UNCHANGED <<inc, view, ballot, falseSusp>>

Restart(s) == /\ s \notin up
              /\ inc[s] < MaxInc
              /\ up' = up \cup {s}
              /\ inc' = [inc EXCEPT ![s] = @ + 1]
              /\ view' = [view EXCEPT ![s] =
                            [q \in Members |-> IF q = s
                                               THEN [inc |-> inc[s] + 1, status |-> ALIVE]
                                               ELSE [inc |-> 0, status |-> ALIVE]]]
              /\ ballot' = [ballot EXCEPT ![s] = 0]
              /\ UNCHANGED <<crashes, falseSusp>>

Next == \/ \E s, q \in Members : Suspect(s, q) \/ DeclareDead(s, q) \/ Exchange(s, q)
        \/ \E s \in Members : Refute(s) \/ RaiseBallot(s) \/ Crash(s) \/ Restart(s)

(* Fair-lossy channels and eventual synchrony: between running processes,  *)
(* exchanges keep happening; crashed processes are eventually suspected;   *)
(* suspicions are eventually settled; suspected processes eventually refute.*)
Fairness == /\ \A s, q \in Members : /\ WF_vars(Exchange(s, q))
                                     /\ WF_vars(SuspectAccurately(s, q))
                                     /\ WF_vars(DeclareDead(s, q))
            /\ \A s \in Members : WF_vars(Refute(s))

Spec == Init /\ [][Next]_vars /\ Fairness

-----------------------------------------------------------------------------
(* Safety *)

\* Nobody knows of an incarnation that has not started.
NoFabrication == \A s, q \in Members : view[s][q].inc <= inc[q]

\* A running process knows its own incarnation.
SelfCurrent == \A s \in up : view[s][s].inc = inc[s]

\* Within one process, knowledge only grows: no entry goes back to an older one.
MonotoneViews == [][\A s, q \in Members :
                      (s \in up /\ s \in up' /\ inc'[s] = inc[s])
                        => AtLeast(view'[s][q], view[s][q])]_vars

-----------------------------------------------------------------------------
(* Liveness *)

Agreement == /\ \A s, t \in up : view[s] = view[t]
             /\ \A s, t \in up : ballot[s] = ballot[t]

Accuracy == \A s, q \in up : view[s][q] = [inc |-> inc[q], status |-> ALIVE]

Completeness == \A s \in up : \A q \in Members \ up : view[s][q].status = DEAD

\* Once crashes and false suspicions stop, all correct processes converge.
Convergence == <>[](Agreement /\ Accuracy /\ Completeness)
=============================================================================
