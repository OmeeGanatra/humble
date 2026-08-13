/// Legal identity and contact points, in one place.
///
/// India's IT Rules 2021 (rule 3(2)) require an intermediary to publish the
/// Grievance Officer's NAME and CONTACT DETAILS, plus the complaint
/// mechanism, prominently in the app — acknowledge within 24 hours, resolve
/// within 15 days. The DPDP Act 2023 separately requires a published contact
/// able to answer questions about how personal data is processed; for a
/// solo operator that is usually the same person.
///
/// These are published to every user, so they must be real. Leave a field
/// empty rather than inventing one: the UI degrades honestly (it says the
/// officer is being appointed and still offers the reporting flow) instead
/// of shipping "[GRIEVANCE OFFICER NAME]" to production.
abstract final class Legal {
  /// Full legal name of the appointed Grievance Officer.
  static const grievanceOfficer = 'Omee Ganatra';

  /// Monitored address that reaches the officer. Published to every user
  /// and in the privacy policy, so it will be scraped: worth moving to a
  /// dedicated address before launch rather than a personal inbox.
  static const grievanceEmail = 'ganatraomee@gmail.com';

  /// Postal address of the operating entity — required alongside the name.
  static const grievanceAddress = '';

  /// The entity that operates the service and is the data fiduciary.
  /// Personal name if a sole proprietorship, the registered company name
  /// otherwise — the two carry different liability, so it is not a guess.
  static const operatorName = '';

  /// Canonical, publicly reachable URL of the privacy policy. App Store
  /// Connect requires this before review; the source lives in docs/PRIVACY.md.
  static const privacyPolicyUrl = '';

  /// Statutory clock, published so the promise is auditable.
  static const acknowledgeWithinHours = 24;
  static const resolveWithinDays = 15;

  static bool get officerAppointed =>
      grievanceOfficer.isNotEmpty && grievanceEmail.isNotEmpty;

  /// What Settings shows under "Grievance officer".
  static String get grievanceBlurb {
    final sla =
        'Complaints are acknowledged within $acknowledgeWithinHours hours '
        'and resolved within $resolveWithinDays days (IT Rules, 2021).';
    if (!officerAppointed) {
      return 'Our Grievance Officer is being appointed. Reports you file in '
          'the app are still received and reviewed, and the same deadlines '
          'apply.\n$sla';
    }
    final address = grievanceAddress.isEmpty ? '' : '\n$grievanceAddress';
    return '$grievanceOfficer\n$grievanceEmail$address\n$sla';
  }
}
