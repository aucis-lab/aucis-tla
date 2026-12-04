---------------------------- MODULE MutantMembershipHub ----------------------------
(* Broken on purpose: every member gossips only to one hub, which gossips to  *)
(* nobody, so news never reaches the other members.                           *)
EXTENDS Membership
Hub == CHOOSE hub \in Members : TRUE
ExchangeToHub(sender, receiver) == /\ receiver = Hub
                                   /\ sender # Hub
                                   /\ Exchange(sender, receiver)
=============================================================================
