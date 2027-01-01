/// Something both partners tick off. The server stores one tick per partner,
/// in slot a or b, and says which slot is yours.
mixin PartnerTicks {
  bool get aDone;
  bool get bDone;
  String get mySlot;

  bool get mineDone => mySlot == 'a' ? aDone : bDone;
  bool get partnerDone => mySlot == 'a' ? bDone : aDone;
}
