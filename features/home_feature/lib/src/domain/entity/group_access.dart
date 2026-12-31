bool canAccessGroup({required String ownerId, required String sharedAccountId, required String? account}) {
  if (sharedAccountId.isNotEmpty) {
    return sharedAccountId == account;
  }

  return ownerId == (account ?? '');
}
