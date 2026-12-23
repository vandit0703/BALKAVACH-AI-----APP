// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'BALKAVACH';

  @override
  String get brandEyebrow => 'KIDS DIGITAL GUARDIAN';

  @override
  String get brandName => 'BALKAVACH';

  @override
  String get retry => 'Try again';

  @override
  String get cancel => 'Cancel';

  @override
  String get optional => 'Optional';

  @override
  String get loading => 'Loading…';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get errorNetwork =>
      'Can\'t reach BALKAVACH. Check your internet connection.';

  @override
  String get errorTimeout =>
      'The server is taking a while. It may be waking up, so please try again.';

  @override
  String get errorSessionExpired =>
      'Your session has ended. Please sign in again.';

  @override
  String get errorForbidden => 'You don\'t have access to this.';

  @override
  String get errorNotFound => 'We couldn\'t find that.';

  @override
  String get errorServer => 'The server had a problem. Please try again soon.';

  @override
  String get welcomeTagline =>
      'Safe Childhood, Smart Future • Play • Learn • Grow Together';

  @override
  String get welcomeMascotLabel => 'Panda';

  @override
  String get welcomeBuddyLabel => 'AI Buddy';

  @override
  String get welcomeBubble => 'Namaste! Choose your language';

  @override
  String get welcomeSelectLanguage => 'Select App Language';

  @override
  String get welcomeChangeAnytime => 'You can change anytime';

  @override
  String get welcomeGetStarted => 'Get Started';

  @override
  String get welcomeFooter =>
      'Private • No BALKAVACH Ads • 100% Parent Controlled';

  @override
  String get consentEyebrow => 'BALKAVACH ECOSYSTEM';

  @override
  String get consentTitle => 'Parent Safety First';

  @override
  String get consentSubtitle =>
      'Your child\'s digital wellbeing and safety are our highest priorities.';

  @override
  String get consentApprovalTitle => 'Parent Approval Required';

  @override
  String get consentApprovalBody =>
      'All child mission submissions and star reward redemptions require your explicit tap.';

  @override
  String get consentAdsTitle => 'About Ads & YouTube';

  @override
  String get consentAdsBody =>
      'BALKAVACH does not add its own ads or third-party advertising services. Educational videos play in YouTube\'s embedded player, which may show ads, and YouTube and Google may process data under their own terms and policies. Our Privacy Policy explains how BALKAVACH handles your family\'s data.';

  @override
  String get consentPrivateTitle => 'Private Family Sanctuary';

  @override
  String get consentPrivateBody =>
      'No public child directories and zero stranger communication.';

  @override
  String get consentGoalsTitle => 'Parent-Controlled Goals';

  @override
  String get consentGoalsBody =>
      'You set everyday missions and review every submission before stars are awarded.';

  @override
  String get consentCheckbox =>
      'I confirm that I am the parent or lawful guardian of each child I add to BALKAVACH, that I have read the Privacy Policy and the Terms of Service, and that I agree to them, including the processing of my child\'s personal data described in the Privacy Policy.';

  @override
  String get consentSelfDeclarationNote =>
      'This is your own declaration. When you sign up, BALKAVACH checks only that you can receive email at your address. It does not verify your identity, your age or your relationship to the child.';

  @override
  String get consentCheckboxRequired =>
      'Please confirm you are the parent or legal guardian to continue.';

  @override
  String get consentContinue => 'I Agree & Continue';

  @override
  String get consentReadPrivacy => 'Read the Privacy Policy';

  @override
  String get consentReadTerms => 'Read the Terms of Service';

  @override
  String get settingsContactGrievance => 'Privacy & grievance contact';

  @override
  String get settingsWithdrawConsent => 'Withdraw consent';

  @override
  String get settingsWithdrawConsentBody =>
      'You can withdraw consent at any time. To stop online speech recognition for a child, turn off that child\'s microphone in \"Talk to Panda: microphone\". To withdraw consent for BALKAVACH as a whole, delete your account; your family\'s data is then deleted as described in the Privacy Policy.';

  @override
  String get settingsWithdrawConsentMicrophone => 'Microphone settings';

  @override
  String get settingsWithdrawConsentDelete => 'Delete my account';

  @override
  String get roleTitle => 'Who is using BALKAVACH?';

  @override
  String get roleSubtitle =>
      'Parents manage the family. Children sign in with their own credentials.';

  @override
  String get roleParent => 'I\'m a Parent';

  @override
  String get roleParentBody =>
      'Sign in, add your children, create missions and approve progress.';

  @override
  String get roleChild => 'I\'m a Child';

  @override
  String get roleChildBody =>
      'Sign in with the username and password your parent created.';

  @override
  String get childLoginTitle => 'Child Login';

  @override
  String get childLoginSubtitle =>
      'Use the username and password your parent created for you.';

  @override
  String get childLoginButton => 'Log in';

  @override
  String get childLoginInvalidCredentials =>
      'Username or password is incorrect.';

  @override
  String get childStartTitle => 'Ask a parent to help';

  @override
  String get childStartBody =>
      'Child mode is started from a parent account. Ask your parent to sign in, choose your profile and tap “Start child mode”.';

  @override
  String get childStartParentSignIn => 'Parent sign in';

  @override
  String get authHeroEyebrow => 'PARENTAL SAFESPHERE GATE';

  @override
  String get authHeroCaption =>
      'Dual-perspective guardianship & child well-being';

  @override
  String get authTitle => 'Parent Login / Register';

  @override
  String get authSubtitle => 'Secure access to your family\'s safety hub';

  @override
  String get authTabSignIn => 'Sign in';

  @override
  String get authTabRegister => 'Create account';

  @override
  String get authFullName => 'Full name';

  @override
  String get authEmail => 'Email';

  @override
  String get authEmailOrUsername => 'Email or username';

  @override
  String get authPassword => 'Password';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authResetSent =>
      'If an account exists, a reset link has been sent.';

  @override
  String get authEmailNotVerified =>
      'Verify your email address before signing in.';

  @override
  String get authVerifyEmail => 'Verify email address';

  @override
  String get emailVerificationTitle => 'Verify your email';

  @override
  String emailVerificationBody(String email) {
    return 'Enter the 6-digit code sent to $email.';
  }

  @override
  String get emailVerificationCode => '6-digit verification code';

  @override
  String get emailVerificationVerify => 'Verify email';

  @override
  String get emailVerificationResend => 'Resend code';

  @override
  String emailVerificationCountdown(int seconds) {
    return 'Resend available in ${seconds}s';
  }

  @override
  String get emailVerificationInvalid =>
      'Enter the 6-digit code from your email.';

  @override
  String get emailVerificationExpired =>
      'This code has expired. Request a new code.';

  @override
  String get emailVerificationAttemptsExceeded =>
      'Too many incorrect attempts. Request a new code.';

  @override
  String get emailVerificationSuccess => 'Email verified. You can now sign in.';

  @override
  String get forgotPasswordBody =>
      'Enter your parent account email and we will send a reset link if an account exists.';

  @override
  String get authUseEmailCode => 'Sign in with an email code instead';

  @override
  String get loginCodeTitle => 'Sign in with an email code';

  @override
  String get loginCodeBody =>
      'Enter your parent account email. If it has a verified account, we will send a 6-digit sign-in code.';

  @override
  String get loginCodeSend => 'Send code';

  @override
  String loginCodeSentBody(String email) {
    return 'If $email belongs to a verified parent account, a 6-digit code is on its way. It expires in 10 minutes.';
  }

  @override
  String get loginCodeLabel => '6-digit sign-in code';

  @override
  String get loginCodeVerify => 'Sign in';

  @override
  String get loginCodeInvalid =>
      'This code is incorrect or has expired. Request a new code.';

  @override
  String get loginCodeChangeEmail => 'Use a different email';

  @override
  String get loginCodeUsePassword => 'Sign in with password instead';

  @override
  String get emailUnavailable =>
      'Email codes are not available right now. Please try again later or use your password.';

  @override
  String get emailVerificationSignedIn =>
      'Email verified. Welcome to BALKAVACH!';

  @override
  String get forgotPasswordSend => 'Send reset link';

  @override
  String get authPasswordHint => 'At least 12 characters';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get authSignInButton => 'Sign in';

  @override
  String get authRegisterButton => 'Create account';

  @override
  String get authUnavailableMethods =>
      'Phone OTP and Google sign-in are not available yet. Please use email and password.';

  @override
  String get authInvalidCredentials => 'Email or password is incorrect.';

  @override
  String get authEmailInUse =>
      'An account with this email already exists. Try signing in.';

  @override
  String get validationNameRequired => 'Please enter a name.';

  @override
  String get validationNameTooShort => 'Use at least 2 characters.';

  @override
  String get validationEmailInvalid => 'Enter a valid email address.';

  @override
  String get validationPasswordRequired => 'Please enter your password.';

  @override
  String get validationUsernameInvalid =>
      'Use 3-32 characters: start with a letter, then use letters, numbers, dots, underscores, or hyphens.';

  @override
  String get validationPasswordTooShort => 'Use at least 12 characters.';

  @override
  String validationTooLong(int max) {
    return 'Use at most $max characters.';
  }

  @override
  String validationNumberRange(int min, int max) {
    return 'Enter a number from $min to $max.';
  }

  @override
  String get parentHubTitle => 'Parent Hub';

  @override
  String parentGreeting(String name) {
    return 'Hello, $name';
  }

  @override
  String get parentSignOut => 'Sign out';

  @override
  String get familyCreateTitle => 'Create your family';

  @override
  String get familyCreateBody => 'Name your family to start adding children.';

  @override
  String get familyNameLabel => 'Family name';

  @override
  String get familyCreateButton => 'Create family';

  @override
  String get consentSyncFailed =>
      'We couldn\'t save your consent record yet. We\'ll retry next time.';

  @override
  String get childrenTitle => 'Your children';

  @override
  String get childrenEmpty =>
      'No child profiles yet. Add your first child to get started.';

  @override
  String get childrenAdd => 'Add child';

  @override
  String get childStartMode => 'Start child mode';

  @override
  String childModeConfirmTitle(String name) {
    return 'Start child mode for $name?';
  }

  @override
  String childModeConfirmBody(String name) {
    return 'This device will switch to $name\'s missions. To come back, a parent must sign in again.';
  }

  @override
  String get childModeConfirm => 'Start';

  @override
  String get parentMissionsTitle => 'Missions';

  @override
  String get parentMissionsEmpty =>
      'No missions yet. Create the first one for your family.';

  @override
  String get parentMissionsNew => 'New mission';

  @override
  String get missionForEveryone => 'Everyone';

  @override
  String missionAssignedTo(String name) {
    return 'For $name';
  }

  @override
  String get createChildEyebrow => 'PLAYFUL SAFETY';

  @override
  String get createChildTitle => 'Add Your Child\'s Profile';

  @override
  String get createChildSubtitle =>
      'Personalize daily habits, missions, and fun learning.';

  @override
  String get createChildName => 'Child\'s name';

  @override
  String get createChildNameHint => 'Preferred nickname';

  @override
  String get createChildUsername => 'Username';

  @override
  String get createChildPassword => 'Password';

  @override
  String get createChildCredentialsButton => 'Show Username & Password';

  @override
  String get createChildCredentialsTitle => 'Child sign-in details';

  @override
  String get createChildCredentialsMissing =>
      'This child does not have sign-in details yet. Set them up now.';

  @override
  String get createChildCredentialsSetup => 'Set up credentials';

  @override
  String get createChildCredentialsSave => 'Save credentials';

  @override
  String get createChildCredentialsSaved => 'Child credentials updated';

  @override
  String get createChildCredentialsUnavailable =>
      'Credentials could not be loaded. Please try again.';

  @override
  String get createChildCredentialsConfigMissing =>
      'Credential retrieval is not configured on the server. Please contact your parent.';

  @override
  String get createChildCredentialsClose => 'Close';

  @override
  String get createChildCredentialsUsername => 'Username';

  @override
  String get createChildCredentialsPassword => 'Password';

  @override
  String get createChildCredentialsShowPassword => 'Show password';

  @override
  String get createChildCredentialsHidePassword => 'Hide password';

  @override
  String get createChildDob => 'Date of birth';

  @override
  String get createChildDobPick => 'Select date';

  @override
  String get createChildDobClear => 'Clear date';

  @override
  String get createChildAvatar => 'Choose Avatar';

  @override
  String get createChildAvatarLocal =>
      'The avatar is saved on this device only.';

  @override
  String get createChildLanguage => 'Child\'s language';

  @override
  String createChildSubmit(String name) {
    return 'Create $name\'s Profile';
  }

  @override
  String get createChildSubmitGeneric => 'Create Profile';

  @override
  String get createChildSuccess => 'Profile created';

  @override
  String get createMissionTitle => 'New mission';

  @override
  String get createMissionName => 'Mission title';

  @override
  String get createMissionDescription => 'What should your child do?';

  @override
  String get createMissionCategory => 'Category';

  @override
  String get createMissionNoCategory => 'No category';

  @override
  String get createMissionAssign => 'Who is it for?';

  @override
  String get createMissionStars => 'Stars';

  @override
  String get createMissionXp => 'XP';

  @override
  String get createMissionSubmit => 'Create mission';

  @override
  String get createMissionSuccess => 'Mission created';

  @override
  String get childHomeTitle => 'Child Home';

  @override
  String get parentGate => 'Parent Gate';

  @override
  String get parentGateTitle => 'Leave child mode?';

  @override
  String get parentGateBody =>
      'A parent will need to sign in again to continue.';

  @override
  String get parentGateLeave => 'Leave';

  @override
  String get parentGateStay => 'Stay';

  @override
  String childHello(String name) {
    return 'Hello $name!';
  }

  @override
  String childLevel(int level) {
    return 'Lv $level';
  }

  @override
  String childLevelName(String name) {
    return '$name • Quest Ready';
  }

  @override
  String get childQuestReady => 'Quest Ready';

  @override
  String get statStars => 'Stars';

  @override
  String get statStreak => 'Streak';

  @override
  String statStreakValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Day',
      one: '1 Day',
    );
    return '$_temp0';
  }

  @override
  String get statXp => 'XP';

  @override
  String get mascotReady => 'Ready for today\'s adventures? 🚀';

  @override
  String mascotMissionsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Complete $count more missions to keep growing!',
      one: 'Complete 1 more mission to keep growing!',
      zero: 'All missions done. Amazing work!',
    );
    return '$_temp0';
  }

  @override
  String get todaysMissions => 'Today\'s Missions';

  @override
  String missionsDone(int done, int total) {
    return '$done of $total Done';
  }

  @override
  String get missionStart => 'Start';

  @override
  String get missionsSeeAll => 'See all missions';

  @override
  String get navHome => 'Home';

  @override
  String get navMissions => 'Missions';

  @override
  String get reviewsUnavailable =>
      'Couldn\'t check for parent reviews right now.';

  @override
  String get missionsTitle => 'My Missions';

  @override
  String missionsFilterAll(int count) {
    return 'All ($count)';
  }

  @override
  String get missionsEmpty => 'No missions yet. Ask your parent to add one!';

  @override
  String get missionsFilterEmpty => 'No missions in this category.';

  @override
  String get pandaSays => 'Panda says:';

  @override
  String get pandaEncourage =>
      '\"Every mission you finish makes you stronger. Keep soaring!\"';

  @override
  String get statusPending => 'Pending Approval';

  @override
  String get statusApproved => 'Approved';

  @override
  String get statusRejected => 'Not approved';

  @override
  String get statusResubmit => 'Try again';

  @override
  String get missionStartMission => 'Start Mission';

  @override
  String get missionDoAgain => 'Do it again';

  @override
  String missionStarsCount(int count) {
    return '$count Stars';
  }

  @override
  String missionXpCount(int count) {
    return '$count XP';
  }

  @override
  String missionDue(String date) {
    return 'Due $date';
  }

  @override
  String get missionDetailTitle => 'Mission details';

  @override
  String get missionWhatToDo => 'What to do';

  @override
  String get missionGuideLearn => 'What you will learn';

  @override
  String get missionGuideNeed => 'What you need';

  @override
  String get missionGuideTime => 'Time needed';

  @override
  String missionGuideTimeValue(int minutes) {
    return 'About $minutes minutes';
  }

  @override
  String get missionGuideSteps => 'Steps';

  @override
  String get missionGuideObserve => 'What to observe';

  @override
  String get missionGuideSubmit => 'What to submit';

  @override
  String get missionGuideSafety => 'Safety';

  @override
  String get missionGuideIncompleteTitle =>
      'These instructions are not ready yet';

  @override
  String get missionGuideIncompleteBody =>
      'Ask a trusted grown-up to look at this mission with you, or choose a different mission.';

  @override
  String get missionNoDescription =>
      'Your parent didn\'t add extra steps. Do your best and tell them about it!';

  @override
  String missionEarn(int stars) {
    return 'Earn $stars stars by finishing this mission.';
  }

  @override
  String get missionWaitingButton => 'Waiting for approval';

  @override
  String get missionNotFound => 'This mission is no longer available.';

  @override
  String get submitTitle => 'Complete Your Mission';

  @override
  String get submitEvidenceTitle => 'Your Mission Evidence';

  @override
  String get submitPhotoUnavailable =>
      'Photo proof isn\'t available yet. Tell your parent what you did instead.';

  @override
  String get submitNoteLabel => 'Tell Mummy & Papa about it';

  @override
  String get submitNoteHint => 'I drew a lion in the jungle!';

  @override
  String get submitPrivacy =>
      'Only visible to your parents in their approval inbox.';

  @override
  String get submitPandaName => 'Panda';

  @override
  String get submitPandaMessage =>
      'Woohoo! Tap below to send this to Mummy & Papa!';

  @override
  String get submitButton => 'Submit for Parent Approval';

  @override
  String submitFooter(int stars) {
    return 'Once approved, $stars stars will be added to your treasure chest!';
  }

  @override
  String get submitNotAssigned => 'This mission belongs to another child.';

  @override
  String get waitingTitle => 'Sent to your parent!';

  @override
  String get waitingBody =>
      'Waiting for parent approval. You\'ll see the result here when your parent reviews it.';

  @override
  String get waitingApprovedTitle => 'Approved! 🎉';

  @override
  String waitingApprovedBody(int stars) {
    return '+$stars stars added to your treasure chest.';
  }

  @override
  String get waitingRejectedTitle => 'Not approved this time';

  @override
  String get waitingRejectedBody => 'Talk to your parent and try again later.';

  @override
  String get waitingResubmitTitle => 'Let\'s try again';

  @override
  String get waitingResubmitBody =>
      'Your parent asked you to redo this mission.';

  @override
  String get waitingCheckAgain => 'Check again';

  @override
  String get waitingBackToMissions => 'Back to missions';

  @override
  String get serverChecking => 'Checking the BALKAVACH server…';

  @override
  String get serverOnline => 'Server online';

  @override
  String get serverDbDown =>
      'Server is up, but its database is unavailable. Sign-in may fail.';

  @override
  String get serverUnreachable =>
      'Can\'t reach the server. It may be starting up.';

  @override
  String get serverStatusNote =>
      'This only checks the connection, not every feature.';

  @override
  String get familyMissing => 'Create your family first on the Parent Hub.';

  @override
  String get filterAllChildren => 'All children';

  @override
  String get someChild => 'Your child';

  @override
  String get navRewards => 'Rewards';

  @override
  String get navGarden => 'Garden';

  @override
  String get edit => 'Edit';

  @override
  String get saveChanges => 'Save changes';

  @override
  String get approvalsAppBar => 'Parent Missions';

  @override
  String get approvalsTitle => 'Mission Approvals';

  @override
  String get approvalsSubtitle =>
      'Review your child\'s offline triumphs and release star rewards.';

  @override
  String approvalsActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Actions',
      one: '1 Action',
    );
    return '$_temp0';
  }

  @override
  String get approvalsOpen => 'Review submitted missions';

  @override
  String approvalsPendingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count waiting for review',
      one: '1 waiting for review',
      zero: 'Nothing waiting for review',
    );
    return '$_temp0';
  }

  @override
  String get approvalsTabPending => 'Pending';

  @override
  String get approvalsTabApproved => 'Approved';

  @override
  String get approvalsTabRetry => 'Retry';

  @override
  String get approvalsTruncated =>
      'Showing the most recently submitted missions only. Older submissions may not appear.';

  @override
  String get approvalsPendingEmpty =>
      'Nothing to review right now. New submissions will appear here.';

  @override
  String get approvalsApprovedEmpty => 'No approved missions yet.';

  @override
  String get approvalsRetryEmpty => 'No missions sent back for a retry.';

  @override
  String approvalsMissionLabel(String title) {
    return 'Mission: $title';
  }

  @override
  String get approvalsMissionRemoved => 'Removed mission';

  @override
  String get approvalsNoNote => 'No note was added.';

  @override
  String approvalsNoteFrom(String name) {
    return '$name\'s Note';
  }

  @override
  String get approvalsPrivacy => 'Visible only to parents in your family.';

  @override
  String get approvalsProofImage => 'Submitted photo';

  @override
  String get approvalsProofUnavailable => 'The photo couldn\'t be loaded.';

  @override
  String approvalsApprove(int stars) {
    return 'Approve & Award +$stars ⭐';
  }

  @override
  String get approvalsAskRetry => 'Ask to Retry ✏️';

  @override
  String get approvalsRetry => 'Ask to retry';

  @override
  String get approvalsDecline => 'Decline';

  @override
  String approvalsRetryTitle(String name) {
    return 'Ask $name to try again?';
  }

  @override
  String approvalsDeclineTitle(String name) {
    return 'Decline $name\'s submission?';
  }

  @override
  String get approvalsNoteLabel => 'Note for your child (optional)';

  @override
  String approvalsApprovedToast(String name, int stars) {
    return 'Approved! $stars stars sent to $name.';
  }

  @override
  String approvalsRetryToast(String name) {
    return '$name will be asked to try again.';
  }

  @override
  String get approvalsDeclinedToast => 'Submission declined.';

  @override
  String get approvalsAlreadyReviewed =>
      'This submission was already reviewed. The list has been refreshed.';

  @override
  String approvalsVideoMinutes(int minutes) {
    return '$minutes min video';
  }

  @override
  String approvalsApprovedToastFull(
    String name,
    int stars,
    int xp,
    int minutes,
  ) {
    return 'Approved! $name earned $stars stars, $xp XP and $minutes minutes of video time.';
  }

  @override
  String get errorApprovalFailed =>
      'The approval could not be saved. Nothing was awarded. Please try again.';

  @override
  String get errorVideoAllowanceUnavailable =>
      'Video time can\'t be granted right now, so this mission wasn\'t approved. Nothing was awarded. Please try again later.';

  @override
  String approvalsStarsCredited(int count) {
    return '+$count Stars credited';
  }

  @override
  String get approvalsRetrySent => 'Retry requested';

  @override
  String get approvalsTipTitle => 'Praise Effort over Perfection';

  @override
  String get approvalsTipBody =>
      'A quick cheer or a loving note when you review helps your child feel proud of the effort, not just the result.';

  @override
  String get reportsAppBar => 'Parent Overview';

  @override
  String get reportsEyebrow => 'Weekly Health & Growth';

  @override
  String reportsWelcome(String name) {
    return 'Welcome, $name';
  }

  @override
  String get reportsOpen => 'Stars, streaks and badges this week';

  @override
  String childNameWithAge(String name, int age) {
    return '$name (Age $age)';
  }

  @override
  String get reportsMissionsDone => 'Missions Done';

  @override
  String reportsActiveDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active days this week',
      one: '1 active day this week',
      zero: 'No active days yet',
    );
    return '$_temp0';
  }

  @override
  String get reportsStarsAwarded => 'Stars Awarded';

  @override
  String reportsStarBalance(int count) {
    return 'Balance: $count stars';
  }

  @override
  String get reportsStreak => 'Day Streak';

  @override
  String reportsLongestStreak(int count) {
    return 'Best: $count days';
  }

  @override
  String get reportsXpEarned => 'XP Earned';

  @override
  String reportsTotalXp(int count) {
    return '$count XP in total';
  }

  @override
  String reportsLevel(int level, String name) {
    return 'Level $level $name';
  }

  @override
  String get reportsChartTitle => 'Weekly Missions Completed';

  @override
  String get reportsChartSubtitle => 'Parent-approved missions per day';

  @override
  String get reportsNoActivity => 'No approved missions this week yet.';

  @override
  String reportsBestDay(String day, int count) {
    return 'Best day: $day ($count completed)';
  }

  @override
  String get reportsNoBadges =>
      'No badges yet. They unlock as missions are approved.';

  @override
  String get reportsVerifiedTitle => 'Parent-Verified Logs';

  @override
  String get reportsVerifiedBody =>
      'All statistics reflect parent-approved missions only.';

  @override
  String get reportsCopySummary => 'Copy Weekly Summary';

  @override
  String get reportsSummaryCopied => 'Weekly summary copied';

  @override
  String reportsSummaryText(
    String name,
    String range,
    int missions,
    int stars,
    int xp,
    int streak,
  ) {
    return '🌟 *BALKAVACH Weekly Progress Report* 🌟\n👤 *Child:* $name\n📅 *Period:* $range\n\n━━━━━━━━━━━━━━━━━━━━━\n✅ *Achievements This Week:*\n• $missions missions approved\n• $stars stars and $xp XP earned\n• $streak-day streak maintained!\n━━━━━━━━━━━━━━━━━━━━━\n\n🛡️ Safe childhood, smart digital future with BALKAVACH.';
  }

  @override
  String get badgesTitle => 'Badges & Trophies';

  @override
  String badgesUnlocked(int count) {
    return '$count Unlocked';
  }

  @override
  String get badgesEmpty => 'Finish missions to unlock your first badge!';

  @override
  String badgeUnlockedOn(String date) {
    return 'Unlocked $date';
  }

  @override
  String get familyManageAppBar => 'Family Management';

  @override
  String get familyManageSubtitle =>
      'Manage your child\'s profile, progress and child mode.';

  @override
  String get childProfileMissing => 'This profile is no longer available.';

  @override
  String get backToParentHub => 'Back to Parent Hub';

  @override
  String childOpenProfile(String name) {
    return 'Open $name\'s profile';
  }

  @override
  String availableStars(int count) {
    return '$count Available Stars';
  }

  @override
  String get viewActivityHistory => 'View Activity History';

  @override
  String missionsApprovedRecently(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missions approved in the last 90 days',
      one: '1 mission approved in the last 90 days',
      zero: 'No missions approved in the last 90 days',
    );
    return '$_temp0';
  }

  @override
  String childModeHint(String name) {
    return 'Hand this device to $name';
  }

  @override
  String get addAnotherChild => '+ Add Another Child';

  @override
  String get profileActive => 'Active';

  @override
  String profileAge(int age) {
    return 'Age: $age yrs';
  }

  @override
  String get editProfileTitle => 'Edit profile';

  @override
  String get profileSaved => 'Profile saved';

  @override
  String get removeChildTitle => 'Remove Profile';

  @override
  String removeChildBody(String name) {
    return 'Deactivates $name\'s profile and child mode. Missions, stars and progress stay stored on the server; permanent deletion is not available in the app yet.';
  }

  @override
  String removeChildButton(String name) {
    return 'Remove $name\'s Profile';
  }

  @override
  String removeChildConfirmTitle(String name) {
    return 'Remove $name\'s profile?';
  }

  @override
  String removeChildConfirmBody(String name) {
    return '$name\'s profile, activity, and proof photos will be permanently deleted, and $name will no longer be able to use child mode.';
  }

  @override
  String get removeChildConfirm => 'Remove';

  @override
  String get removeChildPasswordRequired => 'Please enter your password.';

  @override
  String removeChildDone(String name) {
    return '$name\'s profile was removed.';
  }

  @override
  String get settingsAppBar => 'Parent Settings';

  @override
  String get settingsFamilyAccount => 'Family Account';

  @override
  String get settingsPrimaryAdmin => 'FAMILY OWNER';

  @override
  String get settingsLinkedChildren => 'Linked Explorers';

  @override
  String get settingsSafety => 'Safety & Approvals';

  @override
  String get settingsApprovalTitle => 'Parent approval required';

  @override
  String get settingsApprovalBody =>
      'Every mission and reward request waits for your review before stars change.';

  @override
  String get settingsAlwaysOn => 'Always on';

  @override
  String get settingsPreferences => 'App & Privacy Preferences';

  @override
  String get settingsLanguage => 'App Language';

  @override
  String get settingsChange => 'Change';

  @override
  String get settingsPush => 'Push notifications';

  @override
  String get settingsPushBody => 'Preference saved to your account';

  @override
  String get settingsEmail => 'Email notifications';

  @override
  String get settingsEmailBody => 'BALKAVACH doesn\'t send emails yet.';

  @override
  String get settingsPrivacyTitle => 'Privacy & Consent';

  @override
  String get settingsPrivacyBody =>
      'Consent you gave for your family, as stored by BALKAVACH.';

  @override
  String get settingsNoConsents => 'No consent records yet.';

  @override
  String settingsConsentRow(String version, String date, String status) {
    return 'Parent & guardian terms • version $version • $date • $status';
  }

  @override
  String get settingsConsentActive => 'Active';

  @override
  String get settingsConsentRevoked => 'Revoked';

  @override
  String get settingsLogOut => 'Log Out';

  @override
  String get settingsFooter => 'BALKAVACH • Made for Indian families';

  @override
  String get rewardsTitle => 'Child Rewards';

  @override
  String get rewardsVault => 'BALKAVACH Vault';

  @override
  String get rewardsBalance => 'Current Star Balance';

  @override
  String rewardsBalanceSemantics(int count) {
    return '$count stars in your vault';
  }

  @override
  String rewardsStreak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Days Streak!',
      one: '1 Day Streak!',
      zero: 'Start a streak today!',
    );
    return '$_temp0';
  }

  @override
  String get rewardsCatalog => 'Treasure Catalog';

  @override
  String get rewardsCatalogSoonTitle => 'The treasure shop is coming soon';

  @override
  String get rewardsCatalogSoonBody =>
      'Keep collecting stars! Ask Mummy or Papa which treats your stars can unlock.';

  @override
  String get rewardsMyRequests => 'My reward requests';

  @override
  String get rewardsRequest => 'Reward request';

  @override
  String get rewardsRequestsUnavailable =>
      'Couldn\'t load your reward requests right now.';

  @override
  String get rewardsFulfilled => 'Ready to enjoy';

  @override
  String get rewardsCancelled => 'Cancelled';

  @override
  String get gardenTitle => 'Mindful Garden';

  @override
  String gardenOwner(String name) {
    return '$name\'s Mindful Garden';
  }

  @override
  String gardenStage(String stage) {
    return 'Stage: $stage';
  }

  @override
  String get gardenStageSeed => 'Little Seed';

  @override
  String get gardenStageSprout => 'Tiny Sprout';

  @override
  String get gardenStageSapling => 'Happy Mango Sapling';

  @override
  String get gardenStageTree => 'Blooming Tree';

  @override
  String gardenNextStage(int count, String stage) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more approved missions to reach $stage',
      one: '1 more approved mission to reach $stage',
    );
    return '$_temp0';
  }

  @override
  String get gardenFullBloom => 'Your garden is in full bloom this week! 🌳';

  @override
  String get gardenGrowsHint =>
      'Grows every time Mummy & Papa approve your missions this week.';

  @override
  String get gardenImageLabel => 'Panda watering the garden';

  @override
  String gardenWeeklyMissions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Missions',
      one: '1 Mission',
    );
    return '$_temp0';
  }

  @override
  String get gardenWeeklyBody => 'Approved this week to grow your garden';

  @override
  String get gardenMilestones => 'Decorations & Milestones';

  @override
  String gardenMilestonesCount(int done, int total) {
    return '$done / $total Collected';
  }

  @override
  String get milestoneRainbow => 'Rainbow Arch';

  @override
  String get milestoneSunflower => 'Sunflower Patch';

  @override
  String get milestoneBirdhouse => 'Birdhouse';

  @override
  String get milestoneFountain => 'Fairy Fountain';

  @override
  String get milestoneActive => 'ACTIVE';

  @override
  String get milestoneUnlocked => 'Unlocked';

  @override
  String milestoneEarned(int days) {
    return 'Unlocked by a $days-day streak';
  }

  @override
  String milestoneLocked(int days) {
    return 'Reach a $days-day streak to unlock';
  }

  @override
  String get gardenTipTitle => 'Panda\'s Mindful Tip';

  @override
  String get gardenTipBody =>
      '\"Just 30 minutes of outdoor play keeps your mind fresh and happy!\"';

  @override
  String get editMissionTitle => 'Edit mission';

  @override
  String get createMissionDue => 'Due date';

  @override
  String get createMissionDuePick => 'Set due date';

  @override
  String get createMissionDueClear => 'Clear due date';

  @override
  String get missionStars => 'Star reward';

  @override
  String get missionXp => 'XP reward';

  @override
  String get missionRequireVideo => 'Require verified video watching';

  @override
  String get missionRequiredVideoMinutes => 'Required watched minutes';

  @override
  String missionAmountValidation(int minimum, int maximum) {
    return 'Enter a value from $minimum to $maximum.';
  }

  @override
  String get missionVideoHeader => 'Mission video';

  @override
  String missionVideoProgress(int watched, int required) {
    return 'Verified $watched of $required minutes';
  }

  @override
  String get missionVideoComplete => 'Video requirement complete';

  @override
  String get missionVideoIncomplete =>
      'Watch the required time before submitting.';

  @override
  String get missionVideoInterrupted =>
      'Playback stopped. Your verified progress was saved.';

  @override
  String get missionVideoChoose => 'Choose a video';

  @override
  String get missionVideoNoVideos =>
      'No eligible videos are available right now.';

  @override
  String get missionVideoLoadError =>
      'Mission video progress could not be loaded.';

  @override
  String approvalVideoProgress(int required, int watched) {
    return 'Video requirement: $required min required, $watched min verified';
  }

  @override
  String get missionSaved => 'Mission saved';

  @override
  String get removeMissionButton => 'Remove mission';

  @override
  String get removeMissionConfirmTitle => 'Remove this mission?';

  @override
  String removeMissionConfirmBody(String title) {
    return '\"$title\" will disappear for your children. Missions already sent for review stay on record.';
  }

  @override
  String get removeMissionConfirm => 'Remove';

  @override
  String get removeMissionDone => 'Mission removed';

  @override
  String parentMissionEdit(String title) {
    return 'Edit mission $title';
  }

  @override
  String get showMore => 'Show more';

  @override
  String approvalsPartial(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count missions could not be loaded, so their submissions may be missing.',
      one: '1 mission could not be loaded, so its submissions may be missing.',
    );
    return '$_temp0';
  }

  @override
  String get approvalsUnread =>
      'Some updates are older than the app can load. Older submissions may not appear.';

  @override
  String get submitAddPhoto => 'Add a photo';

  @override
  String get submitTakePhoto => 'Take a photo';

  @override
  String get submitChoosePhoto => 'Choose from gallery';

  @override
  String get submitRemovePhoto => 'Remove photo';

  @override
  String get submitPhotoReady => 'Photo ready to send';

  @override
  String get submitPhotoPreview => 'Preview of your photo';

  @override
  String get submitPhotoHelp =>
      'A photo helps your parent check your mission. You can also just write a note.';

  @override
  String get submitPhotoPickFailed =>
      'We couldn\'t open the camera or gallery. Check the app\'s permission in Settings.';

  @override
  String get submitUploading => 'Sending your photo…';

  @override
  String get errorPhotoTooLarge =>
      'That photo is too large. Try a smaller one.';

  @override
  String get errorPhotoUnsupported => 'Please use a JPEG, PNG or WebP photo.';

  @override
  String get errorPhotoQuota =>
      'You have photos that were not sent yet. Send a mission first.';

  @override
  String get errorPhotoStorage =>
      'Photos can\'t be saved right now. Try again, or send a note instead.';

  @override
  String get errorAlreadyPending =>
      'This mission is already waiting for your parent to check.';

  @override
  String get errorAlreadyCompleted =>
      'You have already completed this mission. Well done!';

  @override
  String get historyTitle => 'Your tries';

  @override
  String historyAttempt(int number) {
    return 'Try $number';
  }

  @override
  String get historyParentNote => 'Note from your parent';

  @override
  String get statusPendingShort => 'Waiting';

  @override
  String get statusApprovedShort => 'Approved';

  @override
  String get statusRejectedShort => 'Try again';

  @override
  String get statusResubmitShort => 'Send again';

  @override
  String get approvalsProofZoom => 'Tap to enlarge';

  @override
  String get close => 'Close';

  @override
  String get rewardsCatalogEmpty =>
      'No rewards yet. Ask your parent to add some!';

  @override
  String get rewardsAsk => 'Ask for this';

  @override
  String rewardsNeedMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more stars to go',
      one: '1 more star to go',
    );
    return '$_temp0';
  }

  @override
  String get rewardsAlreadyAsked => 'Waiting for your parent';

  @override
  String rewardsConfirmTitle(String name) {
    return 'Ask for $name?';
  }

  @override
  String rewardsConfirmBody(int count) {
    return 'This uses $count stars if your parent says yes. Nothing is taken until then.';
  }

  @override
  String get rewardsConfirmYes => 'Yes, ask';

  @override
  String get rewardsAsked => 'Request sent to your parent!';

  @override
  String get rewardsCancelRequest => 'Cancel request';

  @override
  String get rewardsRequestCancelled => 'Request cancelled';

  @override
  String rewardsParentNote(String note) {
    return 'Parent\'s note: $note';
  }

  @override
  String rewardsRequestNamed(String name) {
    return 'Request for $name';
  }

  @override
  String get errorNotEnoughStars => 'There aren\'t enough stars for this.';

  @override
  String get errorRewardPending => 'That reward was already asked for.';

  @override
  String get errorConsentRequired =>
      'A parent needs to accept the current Privacy Policy and Terms of Service in the parent app before this can continue.';

  @override
  String get errorConsentVersionMismatch =>
      'The Privacy Policy or Terms of Service has been updated. Please reopen the app and accept the current version.';

  @override
  String get errorRewardUnavailable => 'That reward isn\'t available any more.';

  @override
  String get parentRewardsTitle => 'Rewards';

  @override
  String get parentRewardsSubtitle => 'Choose rewards and answer requests';

  @override
  String parentRewardsRequestsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests waiting',
      one: '1 request waiting',
      zero: 'No requests waiting',
    );
    return '$_temp0';
  }

  @override
  String get rewardsTabCatalog => 'Rewards';

  @override
  String get rewardsTabRequests => 'Requests';

  @override
  String get rewardsRequestsEmpty => 'No requests waiting.';

  @override
  String get rewardsAddReward => 'Add reward';

  @override
  String get rewardsEditReward => 'Edit reward';

  @override
  String get rewardsFormName => 'Reward name';

  @override
  String get rewardsFormDescription => 'Description';

  @override
  String get rewardsFormCost => 'Star cost';

  @override
  String get rewardsFormType => 'Type';

  @override
  String get rewardTypeCustom => 'Something special';

  @override
  String get rewardTypeGift => 'Gift';

  @override
  String get rewardTypeBook => 'Book';

  @override
  String get rewardTypeOutdoor => 'Outdoor activity';

  @override
  String get rewardTypeScreenTime => 'Screen time';

  @override
  String get rewardsRemove => 'Remove reward';

  @override
  String rewardsRemoveConfirm(String name) {
    return 'Remove $name? Children will no longer see it.';
  }

  @override
  String get rewardsSaved => 'Reward saved';

  @override
  String get rewardsRemoved => 'Reward removed';

  @override
  String rewardsAskedBy(String child, String reward) {
    return '$child asked for $reward';
  }

  @override
  String rewardsApprove(int count) {
    return 'Approve ($count stars)';
  }

  @override
  String get rewardsDecline => 'Decline';

  @override
  String get rewardsMarkGiven => 'Mark as given';

  @override
  String get rewardsCancelRefund => 'Cancel and return stars';

  @override
  String rewardsApprovedToast(int count) {
    return 'Approved. $count stars were taken.';
  }

  @override
  String get rewardsDeclinedToast => 'Request declined';

  @override
  String get rewardsGivenToast => 'Marked as given';

  @override
  String get rewardsRefundedToast => 'Cancelled and stars returned';

  @override
  String get rewardsAlreadyReviewed => 'This request was already handled.';

  @override
  String get rewardsNoteOptional => 'Note for your child (optional)';

  @override
  String get rewardsDeclineTitle => 'Decline this request?';

  @override
  String get save => 'Save';

  @override
  String get reportsPreviousWeek => 'Previous week';

  @override
  String get reportsNextWeek => 'Next week';

  @override
  String get reportsThisWeek => 'This week';

  @override
  String get reportsCategoriesTitle => 'By activity';

  @override
  String get reportsCategoriesEmpty => 'No approved missions this week yet.';

  @override
  String reportsCategoryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missions',
      one: '1 mission',
    );
    return '$_temp0';
  }

  @override
  String get reportsUncategorised => 'Other';

  @override
  String reportsPendingNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missions waiting for your review',
      one: '1 mission waiting for your review',
    );
    return '$_temp0';
  }

  @override
  String reportsRetryNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count missions need another try',
      one: '1 mission needs another try',
    );
    return '$_temp0';
  }

  @override
  String reportsTimezoneNote(String zone) {
    return 'Days follow $zone time.';
  }

  @override
  String get rewardsShareAction => 'Share';

  @override
  String rewardsShareSubject(String name) {
    return '$name\'s BALKAVACH Achievement Report ⭐';
  }

  @override
  String rewardsShareText(String name, int stars, int streak, int badges) {
    return '🌟 *$name is thriving on BALKAVACH!*\n\n━━━━━━━━━━━━━━━━━━━━━\n⭐  *Star Balance:*  $stars stars\n🔥  *Current Streak:*  $streak days in a row!\n🏆  *Badges Earned:*  $badges achievements unlocked\n━━━━━━━━━━━━━━━━━━━━━\n\n$name is learning, growing and earning rewards on BALKAVACH! 📚✨';
  }

  @override
  String rewardsShareBadgeText(String badge) {
    return '🏆 *Achievement Unlocked on BALKAVACH!*\n\n🎖️  *\"$badge\"*\n\nI earned this badge on BALKAVACH! 📚⭐';
  }

  @override
  String get reportsShare => 'Share progress';

  @override
  String reportsShareSubject(String name) {
    return '$name\'s weekly progress';
  }

  @override
  String get reportsShareFailed => 'Couldn\'t open sharing. Try Copy instead.';

  @override
  String get maintenanceDefault =>
      'BALKAVACH is being updated. Some things may not work for a while.';

  @override
  String get settingsTimezone => 'Time zone';

  @override
  String get settingsTimezoneBody =>
      'Decides which day a mission counts for in reports and streaks. Saved to your family.';

  @override
  String settingsTimezoneUseDevice(String zone) {
    return 'Use this phone\'s time zone ($zone)';
  }

  @override
  String get settingsTimezoneSaved => 'Time zone saved';

  @override
  String get settingsSavedWhereTitle => 'What is saved where';

  @override
  String get settingsSavedAccount =>
      'Saved to your account: language, push choice, family time zone, consent.';

  @override
  String get settingsSavedDevice =>
      'Saved on this phone only: each child\'s avatar picture.';

  @override
  String get settingsPrivacySafetyTitle => 'Privacy & safety';

  @override
  String get safetyPointFamilyOnly =>
      'Missions, photos and progress can only be seen by your family\'s parents and by the child they belong to.';

  @override
  String get safetyPointPhotos =>
      'Photos are checked, resized and stripped of location details before they are saved.';

  @override
  String get safetyPointChildMode =>
      'Child mode never has your email or password and cannot open parent screens.';

  @override
  String get safetyPointApprovals =>
      'Stars, XP and rewards only change after a parent decides.';

  @override
  String get safetyPointNotifications =>
      'Notifications never show your child\'s name or mission details.';

  @override
  String get safetyPointNoAds =>
      'BALKAVACH adds no ads of its own; YouTube videos may show YouTube\'s ads.';

  @override
  String get childSignOutDevices => 'Sign out on all devices';

  @override
  String childSignOutDevicesBody(String name) {
    return 'Ends $name\'s sign-in everywhere, for example on a lost tablet.';
  }

  @override
  String get childSignOutDevicesDone => 'Signed out on all devices';

  @override
  String get childSignOutDevicesConfirm => 'Sign out';

  @override
  String get navLearn => 'Learn';

  @override
  String get learnTitle => 'Learn & Watch';

  @override
  String get learnAll => 'All';

  @override
  String get learnEmpty => 'Nothing to learn here yet. Check back soon!';

  @override
  String get learnOpen => 'Open';

  @override
  String get learnOpensOutside => 'Opens in your browser or the video app.';

  @override
  String get learnOpenFailed => 'We couldn\'t open that link.';

  @override
  String get learnLinkNeedsGrownUp =>
      'Ask a grown-up to open this link in parent mode.';

  @override
  String get learnLocked => 'Ask your parent to unlock this with a reward.';

  @override
  String get learnNotReady => 'This one isn\'t ready to play yet.';

  @override
  String get learnTypeVideo => 'Video';

  @override
  String get learnTypeArticle => 'Article';

  @override
  String get learnTypeLink => 'Link';

  @override
  String get learnTypeDocument => 'Document';

  @override
  String get learnTypeActivity => 'Activity';

  @override
  String get learnCategoryLearning => 'Learning';

  @override
  String get learnCategoryStories => 'Stories';

  @override
  String get learnCategoryScience => 'Science';

  @override
  String get learnCategoryCreativity => 'Creativity';

  @override
  String get learnCategoryHealthyHabits => 'Healthy Habits';

  @override
  String get learnMore => 'Load more';

  @override
  String get gardenCollection => 'Garden collection';

  @override
  String gardenCollectionCount(int unlocked, int total) {
    return '$unlocked of $total unlocked';
  }

  @override
  String gardenServerStage(String name) {
    return 'Garden size: $name';
  }

  @override
  String gardenXpToNext(int count) {
    return '$count XP until it grows again';
  }

  @override
  String get gardenStageYoungTree => 'Young tree';

  @override
  String get gardenStageBlossom => 'In blossom';

  @override
  String get gardenStageOrchard => 'Orchard';

  @override
  String get gardenItemFirstMission => 'Little fence';

  @override
  String get gardenItemMissionMaster => 'Garden gate';

  @override
  String get gardenItemStarCollector => 'Star lantern';

  @override
  String get gardenItemXpClimber => 'Flower bed';

  @override
  String get gardenItemThreeDayStreak => 'Rainbow';

  @override
  String get gardenItemWeekWarrior => 'Fountain';

  @override
  String gardenItemLocked(String badge) {
    return 'Earn the “$badge” badge to unlock';
  }

  @override
  String get gardenItemUnknown => 'Garden surprise';

  @override
  String get createMissionIdeas => 'Choose from ideas';

  @override
  String get createMissionIdeasTitle => 'Mission ideas';

  @override
  String get createMissionIdeasEmpty => 'No ideas available right now.';

  @override
  String get createMissionIdeasHint => 'You can change anything before saving.';

  @override
  String get validationFieldInvalid => 'Please check this field and try again.';

  @override
  String get requiredFieldsHint => 'Fields marked * are required.';

  @override
  String requiredFieldSemantics(String label) {
    return '$label, required';
  }

  @override
  String get validationDobRequired => 'Please select a date of birth.';

  @override
  String get validationDobFuture => 'Date of birth must be in the past.';

  @override
  String get validationDobAgeRange =>
      'Children must be between 3 and 15 years old.';

  @override
  String get validationLanguageRequired => 'Please choose a language.';

  @override
  String get errorUsernameTaken => 'That username is already taken.';

  @override
  String get navProfile => 'Profile';

  @override
  String get profileTitle => 'My Profile';

  @override
  String get watchTitle => 'Watch & Learn';

  @override
  String get navWatch => 'Watch';

  @override
  String get watchSessionFirst => 'Warm-up watch';

  @override
  String get watchSessionSecond => 'Bonus watch';

  @override
  String get watchUnavailableTitle => 'Videos aren\'t ready yet';

  @override
  String get watchUnavailableBody =>
      'Your grown-ups are still setting up videos. Your missions are open in the meantime!';

  @override
  String get watchDisabledTitle => 'Videos are switched off';

  @override
  String get watchDisabledBody =>
      'A parent turned off videos for now. You can still do your missions.';

  @override
  String get watchMissionsOpen => 'Go to missions';

  @override
  String get watchBrowseLearn => 'Browse learning';

  @override
  String watchGateMissionsLocked(int minutes) {
    return 'Watch $minutes min to unlock today\'s missions';
  }

  @override
  String get watchGateMissionsUnlocked => 'Missions unlocked. Nice work!';

  @override
  String get watchGateAwaitingApproval =>
      'Your grown-up is checking your missions';

  @override
  String get watchGateSecondLocked =>
      'Finish today\'s missions to unlock bonus videos';

  @override
  String get watchGateSecondUnlocked => 'Bonus videos unlocked!';

  @override
  String get watchGateComplete => 'All done for today. Amazing!';

  @override
  String watchMinutesLeft(int minutes) {
    return '$minutes min to go';
  }

  @override
  String watchTimeToday(int watched, int total) {
    return '$watched of $total min watched today';
  }

  @override
  String get watchNoVideos => 'No videos here yet. Check back soon!';

  @override
  String get learnOpenLearn => 'Open Learn & Watch';

  @override
  String get profileLanguageHelp => 'Changes the app language on this phone.';

  @override
  String get videoPlay => 'Play';

  @override
  String get videoPause => 'Pause';

  @override
  String get videoRetry => 'Try again';

  @override
  String get videoPlaybackFailed => 'We couldn\'t play this video.';

  @override
  String get videoProgressLabel => 'Video progress';

  @override
  String get videoWatchInApp => 'Watch now';

  @override
  String get videoNotPlayableInApp => 'This one opens outside the app.';

  @override
  String get videoFeedTitle => 'Videos';

  @override
  String get videoFeedOpen => 'More videos';

  @override
  String get videoFeedLearnTab => 'Learn';

  @override
  String get videoFeedShortsTab => 'Shorts';

  @override
  String get videoFeedEmpty =>
      'No videos here yet. New videos appear after our team checks they are right for kids.';

  @override
  String get videoFeedAdsNotice =>
      'Videos from YouTube play in YouTube\'s own player and may show ads.';

  @override
  String get youtubeLeaveTitle => 'Leave BALKAVACH?';

  @override
  String get youtubeLeaveBody =>
      'This opens YouTube outside the app. Ask a grown-up before you continue.';

  @override
  String get youtubeLeaveOpen => 'Open YouTube';

  @override
  String get youtubeLeaveStay => 'Stay here';

  @override
  String get youtubeLeaveBlocked =>
      'Videos play only inside BALKAVACH, so this link stays closed.';

  @override
  String get videoShareBlocked => 'Sharing videos is turned off for children.';

  @override
  String get youtubeOtherVideoBlocked =>
      'That video isn\'t in BALKAVACH, so it can\'t play here.';

  @override
  String get youtubePlayerError => 'This video can\'t play right now.';

  @override
  String get videoReport => 'Report this video';

  @override
  String get videoReportTitle => 'Report this video';

  @override
  String get videoReportBody =>
      'For grown-ups: tell us what\'s wrong. The video is hidden while our team checks it.';

  @override
  String get videoReportDetails => 'Anything else? (optional)';

  @override
  String get videoReportSend => 'Send report';

  @override
  String get videoReportCancel => 'Cancel';

  @override
  String get videoReportSent => 'Thank you. Our team will review this video.';

  @override
  String get videoReportFailed =>
      'Couldn\'t send the report. Please try again.';

  @override
  String get videoReportReasonInappropriate => 'Not suitable for children';

  @override
  String get videoReportReasonScary => 'Scary';

  @override
  String get videoReportReasonViolent => 'Violent';

  @override
  String get videoReportReasonMisleading => 'Misleading';

  @override
  String get videoReportReasonAdvertising => 'Ads or selling';

  @override
  String get videoReportReasonOther => 'Something else';

  @override
  String get shortsTitle => 'Shorts';

  @override
  String get shortsSeeAll => 'See all';

  @override
  String get shortsSwipeHint => 'Swipe up for the next video';

  @override
  String get shortsEnd => 'You\'ve seen all the shorts for now!';

  @override
  String get videoBack => 'Back';

  @override
  String get videoMute => 'Mute';

  @override
  String get videoUnmute => 'Turn sound on';

  @override
  String get videoShare => 'Share';

  @override
  String get videoShareTitle => 'Share this video?';

  @override
  String get videoShareBody =>
      'Sharing opens another app. Ask a grown-up first.';

  @override
  String get videoShareCancel => 'Not now';

  @override
  String get videoShareFailed => 'Couldn\'t open sharing.';

  @override
  String get videoNeedsGrownUp =>
      'This video unlocks with a reward from your grown-up.';

  @override
  String get videoNotEmbeddable =>
      'This video can\'t play inside BALKAVACH. Try another one!';

  @override
  String get videoLoading => 'Loading…';

  @override
  String get videoUpNext => 'Up next';

  @override
  String get videoPlayNext => 'Next video';

  @override
  String get videoFullscreen => 'Full screen';

  @override
  String get videoExitFullscreen => 'Exit full screen';

  @override
  String get videoBadgeShort => 'Short';

  @override
  String get videoBadgeYouTube => 'YouTube';

  @override
  String get watchGreeting => 'What shall we watch today?';

  @override
  String get watchGreetingBody =>
      'Every video here was checked to be right for kids.';

  @override
  String get watchShortsSection => 'Quick videos';

  @override
  String get watchContinue => 'Continue watching';

  @override
  String get parentWatchHistoryTitle => 'Video history';

  @override
  String get parentWatchHistorySubtitle =>
      'Review watched videos and allow replay';

  @override
  String get parentWatchHistoryEmpty => 'No video history yet.';

  @override
  String get videoAllowReplay => 'Allow replay';

  @override
  String get videoReplayEnabled => 'Replay allowed';

  @override
  String get videoWatchProgress => 'Video watch progress';

  @override
  String get watchTopicsSection => 'Explore topics';

  @override
  String get watchVideosSection => 'Videos to learn from';

  @override
  String get watchPickedSection => 'Picked by grown-ups';

  @override
  String get watchNothingYet =>
      'No videos here right now. Check back soon, or try a mission!';

  @override
  String get shortsMore => 'more';

  @override
  String get shortsLess => 'less';

  @override
  String get shortsShowMore => 'Show more';

  @override
  String get shortsShowLess => 'Show less';

  @override
  String get shortsActionSound => 'Sound';

  @override
  String get shortsActionReport => 'Report';

  @override
  String get streakTitle => 'My Streak';

  @override
  String get streakActive => 'Active Streak';

  @override
  String get streakAtRisk => 'Streak at Risk';

  @override
  String get streakBroken => 'Streak Broken';

  @override
  String get streakRecovered => 'Streak Recovered!';

  @override
  String streakDaysRemaining(int days, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    String _temp1 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return '$_temp0 $_temp1 remaining';
  }

  @override
  String streakHoursRemaining(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return '$_temp0 remaining';
  }

  @override
  String get streakComplete => 'Complete a mission to keep your streak going!';

  @override
  String streakLongest(int count) {
    return 'Longest: $count days';
  }

  @override
  String get streakStartNew => 'Complete a mission to start your streak!';

  @override
  String get streakNoActivity => 'No activity recorded yet';

  @override
  String videoAllowanceRemaining(int minutes) {
    return '${minutes}m video time left today';
  }

  @override
  String get videoAllowanceLocked => 'Video time locked';

  @override
  String get videoAllowanceUnlockHint =>
      'Your free time is used. Ask a grown-up about more.';

  @override
  String videoFreeRemaining(int remaining, int total) {
    return 'Daily free video: $remaining of $total minutes left';
  }

  @override
  String videoMissionRemaining(int minutes) {
    return 'Mission video: $minutes extra minutes';
  }

  @override
  String get videoTimeExhaustedTitle => 'Video time is done for today';

  @override
  String get videoTimeExhaustedBody =>
      'You’ve used today’s video time. Finish a mission and ask your grown-up to approve it to earn more.';

  @override
  String get videoGoToMissions => 'Go to Missions';

  @override
  String get videoBackToHome => 'Back to Home';

  @override
  String get parentGateScreenTitle => 'Parent sign-in';

  @override
  String get parentGateScreenBody =>
      'To leave child mode, enter the PIN or password of a parent in this family.';

  @override
  String get parentGateContinue => 'Continue';

  @override
  String get parentGateBackToChild => 'Back to child mode';

  @override
  String parentGateAttemptsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attempts left',
      one: '1 attempt left',
    );
    return '$_temp0';
  }

  @override
  String parentGateLocked(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Too many incorrect attempts. Try again in $_temp0.';
  }

  @override
  String get resetPasswordTitle => 'Set a new password';

  @override
  String get resetPasswordBody =>
      'Choose a new password for your parent account.';

  @override
  String get resetPasswordNew => 'New password';

  @override
  String get resetPasswordConfirm => 'Confirm new password';

  @override
  String get resetPasswordMismatch => 'The two passwords do not match.';

  @override
  String get resetPasswordSubmit => 'Save new password';

  @override
  String get resetPasswordDone =>
      'Your password was changed. Sign in with your new password.';

  @override
  String get resetPasswordInvalid =>
      'This reset link is invalid or has expired. Request a new one.';

  @override
  String get resetPasswordToSignIn => 'Go to sign in';

  @override
  String get videoOfflinePaused => 'Video paused: we can’t reach the internet.';

  @override
  String get videoTimeCheckFailed =>
      'We couldn’t check your video time. Please try again.';

  @override
  String videoLockSummary(int watched, int earned) {
    return 'You watched $watched of $earned minutes today.';
  }

  @override
  String get parentVideoSummaryTitle => 'Today\'s video time';

  @override
  String get parentVideoEarned => 'Earned';

  @override
  String get parentVideoWatched => 'Watched';

  @override
  String get parentVideoLeft => 'Left';

  @override
  String parentVideoCap(int minutes) {
    return 'Daily cap: $minutes min';
  }

  @override
  String parentVideoFree(int minutes) {
    return 'Includes $minutes free minutes';
  }

  @override
  String get parentVideoMissionsTitle => 'Missions that earned time';

  @override
  String get parentVideoNoMissions =>
      'No mission has earned video time yet today.';

  @override
  String parentVideoMissionUsed(int used, int granted) {
    return '$used of $granted min used';
  }

  @override
  String get parentVideoSummaryFailed => 'Couldn’t load video time.';

  @override
  String get videoUpNextEmpty => 'No more videos right now. Check back soon!';

  @override
  String get videoUpNextFailed => 'We couldn’t load more videos.';

  @override
  String get videoWatchNext => 'Watch next';

  @override
  String get videoWatchAgain => 'Watch again';

  @override
  String get notifTitle => 'Notifications';

  @override
  String get notifCatAll => 'All';

  @override
  String get notifCatMissions => 'Missions';

  @override
  String get notifCatRewards => 'Rewards';

  @override
  String get notifCatVideos => 'Videos';

  @override
  String get notifCatStreaks => 'Streaks';

  @override
  String get notifCatOther => 'Other';

  @override
  String get notifEmpty => 'Nothing new yet. Check back soon!';

  @override
  String get notifEmptyFiltered => 'Nothing in this group.';

  @override
  String get notifMarkAllRead => 'Mark all as read';

  @override
  String get notifUnread => 'Unread';

  @override
  String get inviteTitle => 'Invite other parents';

  @override
  String get inviteCardPanda => 'Panda, the BALKAVACH guide';

  @override
  String get inviteCardHeadline => 'Missions first, then videos';

  @override
  String get inviteCardBody =>
      'Daily missions, a parent in charge, and safe video time that children earn.';

  @override
  String get inviteMessage =>
      'Try BALKAVACH with your child: daily missions first, then safe video time, with a parent in charge.';

  @override
  String get inviteWhatsApp => 'Share on WhatsApp';

  @override
  String get inviteShare => 'Share…';

  @override
  String get inviteShareImage => 'Share the card as a picture';

  @override
  String get inviteShareFailed => 'Couldn’t open sharing.';

  @override
  String get invitePrivacyNote =>
      'This card has no information about your child.';

  @override
  String get settingsInviteSubtitle => 'Share BALKAVACH with another family';

  @override
  String get pandaName => 'Panda';

  @override
  String get pandaGreeting1 => 'Hi! Ready for today’s missions?';

  @override
  String get pandaGreeting2 => 'Hello, friend! Let’s do something great today.';

  @override
  String get pandaMissionsReady1 =>
      'Your missions are ready. Pick the one you like!';

  @override
  String get pandaMissionsReady2 =>
      'New missions are waiting. Which one will you try?';

  @override
  String get pandaMissionSubmitted1 =>
      'Well done! Your grown-up will take a look.';

  @override
  String get pandaMissionSubmitted2 =>
      'Sent! Now we wait for your grown-up to check it.';

  @override
  String get pandaMissionApproved1 => 'Your mission was approved. Great job!';

  @override
  String get pandaMissionApproved2 =>
      'Approved! You did it. I’m so proud of you!';

  @override
  String pandaVideoUnlocked1(int minutes) {
    return 'You unlocked $minutes minutes of video time!';
  }

  @override
  String pandaVideoUnlocked2(int minutes) {
    return 'Yay! $minutes minutes of videos are yours.';
  }

  @override
  String get pandaVideoLow1 =>
      'Only a little video time is left. Finish up soon!';

  @override
  String get pandaVideoLow2 => 'Almost time to stop. Pick a good ending spot!';

  @override
  String get pandaVideoUp1 =>
      'Video time is done for now. Let’s rest our eyes and pick a mission!';

  @override
  String get pandaVideoUp2 =>
      'That’s all the video time for today. Let’s try a mission!';

  @override
  String pandaGreetingNamed1(String name) {
    return 'Hi $name! Ready for today’s missions?';
  }

  @override
  String pandaGreetingNamed2(String name) {
    return 'Hello, $name! Let’s do something great today.';
  }

  @override
  String pandaMissionIntro1(String title) {
    return 'Today’s mission: $title. Want to try it?';
  }

  @override
  String pandaMissionIntro2(String title) {
    return 'Here’s one for you: $title. You can do it!';
  }

  @override
  String pandaRewardExplain1(int stars) {
    String _temp0 = intl.Intl.pluralLogic(
      stars,
      locale: localeName,
      other: '$stars stars',
      one: '1 star',
    );
    return 'Finish it, get it approved, and you earn $_temp0 plus video time!';
  }

  @override
  String pandaRewardExplain2(int stars) {
    String _temp0 = intl.Intl.pluralLogic(
      stars,
      locale: localeName,
      other: '$stars stars',
      one: '1 star',
    );
    return 'Your reward: $_temp0 and more video time once a grown-up approves.';
  }

  @override
  String get pandaTalkOpen => 'Talk to Panda';

  @override
  String get pandaTalkClose => 'Close';

  @override
  String get pandaStateIdle => 'Tap the mic and talk to me!';

  @override
  String get pandaStateListening => 'I’m listening…';

  @override
  String get pandaStateThinking => 'Hmm, let me think…';

  @override
  String get pandaStateSpeaking => 'Panda is talking';

  @override
  String get pandaStateHappy => 'Yay!';

  @override
  String get pandaStateCurious => 'Your turn! Tap the mic to answer.';

  @override
  String get pandaStateSleepy => 'Panda is a little sleepy';

  @override
  String get pandaMicButton => 'Talk';

  @override
  String get pandaHoldToTalk => 'Hold to talk';

  @override
  String get pandaListeningReleaseToSend => 'I’m listening… let go to send';

  @override
  String get pandaSlideToCancel => 'Slide off to cancel';

  @override
  String get pandaHoldToTalkHint =>
      'Press and hold the mic button while you talk, then let go.';

  @override
  String get pandaHoldToTalkA11yHint =>
      'Double-tap and hold, then speak. Lift your finger to send.';

  @override
  String get pandaStopButton => 'Stop';

  @override
  String get pandaTypeButton => 'Type instead';

  @override
  String get pandaTypeHint => 'Type to Panda…';

  @override
  String get pandaSend => 'Send';

  @override
  String get pandaYou => 'You';

  @override
  String get pandaMicExplainTitle => 'Can Panda use the microphone?';

  @override
  String get pandaMicExplainBody =>
      'Panda only listens after you tap the mic, and stops when you finish talking. Your phone’s speech service turns your words into text. On many phones this is a Google service that may use the internet. BALKAVACH does not keep any recording. You can always type instead.';

  @override
  String get pandaMicAllow => 'Yes, use the mic';

  @override
  String get pandaMicNotNow => 'Not now';

  @override
  String get pandaErrorMicDenied =>
      'I can’t use the microphone. That’s okay, you can type to me!';

  @override
  String get pandaErrorMicUnavailable =>
      'Listening doesn’t work on this device. You can type to me!';

  @override
  String get pandaErrorNotHeard =>
      'I couldn’t hear you. Try again or type to me!';

  @override
  String get pandaErrorNetwork =>
      'Oops, I can’t reach my home right now. Check the internet and try again.';

  @override
  String get pandaErrorBusy =>
      'Let’s take a little break. Try again in a minute!';

  @override
  String get pandaListenLanguageMissing =>
      'This device can’t hear this language yet. Please type to me!';

  @override
  String get pandaVoiceMissing =>
      'Panda’s voice isn’t available in this language on this device. Read along!';

  @override
  String get pandaSuggestMission => 'My mission';

  @override
  String get pandaSuggestVideo => 'Video time';

  @override
  String get pandaSuggestJoke => 'Tell a joke';

  @override
  String get pandaSuggestFact => 'Fun fact';

  @override
  String get pandaSuggestDraw => 'Drawing idea';

  @override
  String get pandaSuggestStars => 'My stars';

  @override
  String get pandaSuggestRiddle => 'Riddle';

  @override
  String get pandaSuggestStory => 'Story';

  @override
  String get pandaSuggestGame => 'Game';

  @override
  String get pandaSuggestQuiz => 'Quiz';

  @override
  String get videoLockStepsTitle => 'How to get more video time';

  @override
  String get videoLockStep1 => 'Pick a mission';

  @override
  String get videoLockStep2 => 'Finish it and send it';

  @override
  String get videoLockStep3 => 'Your grown-up checks it and approves';

  @override
  String get videoLockStepsNote =>
      'New video time shows up here by itself once it is approved.';

  @override
  String get videoLockChecking => 'Checking your video time…';

  @override
  String get videoLockCheckAgain => 'Check again';

  @override
  String get videoLockTimeBackTitle => 'Video time is back!';

  @override
  String videoLockTimeBackBody(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'You have $minutes minutes of video time.',
      one: 'You have 1 minute of video time.',
    );
    return '$_temp0';
  }

  @override
  String get videoLockWatchNow => 'Watch videos';

  @override
  String videoLowTimeNotice(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          'About $minutes minutes of video time left. Time to finish up your video!',
      one: 'About 1 minute of video time left. Time to finish up your video!',
    );
    return '$_temp0';
  }

  @override
  String get notifPrefsTitle => 'Notification preferences';

  @override
  String get notifPrefsEntrySubtitle =>
      'Choose which alerts reach your family\'s phones, and set quiet hours';

  @override
  String get notifPrefsParentOnly =>
      'Only a parent can change notification preferences.';

  @override
  String get notifPrefsIntro =>
      'These choices decide which alerts pop up on your family\'s phones. Everything still appears in the app\'s notification list, so nothing is lost.';

  @override
  String get notifPrefsPushOff =>
      'Push notifications are turned off for your account on this phone, so alerts will only appear inside the app.';

  @override
  String get notifPrefsPushDenied =>
      'This phone is not allowed to show notifications. Allow them in the phone\'s settings to receive alerts.';

  @override
  String get notifPrefsPushUnavailable =>
      'This version of the app cannot receive push alerts yet. Your choices are still saved for the family.';

  @override
  String get notifPrefsGroupMissions => 'Missions';

  @override
  String get notifPrefsGroupStreaks => 'Streaks';

  @override
  String get notifPrefsGroupVideos => 'Video time';

  @override
  String get notifPrefsGroupRewards => 'Rewards and badges';

  @override
  String get notifPrefsGroupSafety => 'Safety';

  @override
  String get notifPrefsNewMissions => 'New missions';

  @override
  String get notifPrefsNewMissionsBody =>
      'Tell your child when a new mission is ready for them.';

  @override
  String get notifPrefsMissionReviews => 'Mission approvals';

  @override
  String get notifPrefsMissionReviewsBody =>
      'Tell you when a mission is waiting for review, and your child when it is approved or needs another try.';

  @override
  String get notifPrefsStreaks => 'Streak reminders and milestones';

  @override
  String get notifPrefsStreaksBody =>
      'Remind your child when a streak is at risk and celebrate new milestones.';

  @override
  String get notifPrefsVideoAllowance => 'Video time updates';

  @override
  String get notifPrefsVideoAllowanceBody =>
      'Tell your child when they earn video time and when only a little is left.';

  @override
  String get notifPrefsVideoTimeUp => 'Video time finished';

  @override
  String get notifPrefsVideoTimeUpBody =>
      'Tell your child when today\'s video time has run out.';

  @override
  String get notifPrefsRewards => 'Rewards and badges';

  @override
  String get notifPrefsRewardsBody =>
      'Reward requests, approvals and new badges.';

  @override
  String get notifPrefsSafety => 'Safety alerts';

  @override
  String get notifPrefsSafetyBody =>
      'For example, several wrong parent sign-in attempts on a child\'s device.';

  @override
  String get notifPrefsAlwaysOnNote => 'Always on for your child\'s safety.';

  @override
  String get notifPrefsQuietTitle => 'Quiet hours';

  @override
  String get notifPrefsQuietSwitch => 'Pause alerts during quiet hours';

  @override
  String get notifPrefsQuietBody =>
      'No alerts pop up during this time. They wait in the app\'s notification list instead.';

  @override
  String get notifPrefsQuietStart => 'Starts';

  @override
  String get notifPrefsQuietEnd => 'Ends';

  @override
  String notifPrefsQuietOvernight(String start, String end) {
    return 'Runs overnight, from $start until $end the next morning.';
  }

  @override
  String notifPrefsQuietZone(String zone) {
    return 'Times are in your family\'s time zone: $zone';
  }

  @override
  String get notifPrefsQuietZoneDefault =>
      'Your family has no time zone saved yet, so UTC is used. Open Settings on a parent\'s phone to save it automatically.';

  @override
  String get notifPrefsQuietSafetyNote =>
      'Safety alerts are still sent during quiet hours.';

  @override
  String get notifPrefsQuietSame => 'Start and end times must be different.';

  @override
  String get videoTicketStarting => 'Getting your video ready…';

  @override
  String get videoTicketSuperseded =>
      'This video started playing on another device, so it stopped here. Tap Try again to watch here instead.';

  @override
  String get videoTicketStopped =>
      'The video stopped. Tap Try again to keep watching.';

  @override
  String get videoTicketRevoked => 'This video isn’t available right now.';

  @override
  String get videoUpdateRequired =>
      'This version of BALKAVACH can’t play videos any more. Ask a grown-up to update the app.';

  @override
  String get pandaVoiceNeedsParent =>
      'Talking out loud to Panda needs a grown-up’s OK first. You can type to Panda instead!';

  @override
  String get pandaVoiceTurnedOff =>
      'A grown-up has turned off talking out loud to Panda. You can type to Panda instead!';

  @override
  String get pandaMicExplainBodyOnDevice =>
      'Panda only listens after you tap the mic, and stops when you finish talking. Your phone turns your words into text right here on the phone, so your voice is not sent anywhere. BALKAVACH does not keep any recording. You can always type instead.';

  @override
  String get pandaConsentTitle => 'Talk to Panda: microphone';

  @override
  String get pandaConsentEntrySubtitle =>
      'Choose which children may talk to Panda out loud';

  @override
  String get pandaConsentParentOnly => 'Only a parent can change this.';

  @override
  String get pandaConsentIntro =>
      'The microphone stays off until you agree, child by child. Typing to Panda always works.';

  @override
  String get pandaConsentDisclosure =>
      'Panda listens only after your child taps the microphone, and stops when they finish talking. Your phone’s speech service turns the words into text. On many Android phones this is a Google service that may process the audio over the internet under Google’s terms. BALKAVACH keeps no recording and does not store what your child says; Panda’s reply is chosen from lines we wrote. Panda’s voice also comes from your phone’s text-to-speech service. You can turn the microphone off again at any time.';

  @override
  String get pandaConsentOn => 'Allowed to talk out loud';

  @override
  String get pandaConsentOff => 'Microphone off (typing only)';

  @override
  String pandaConsentDialogTitle(String name) {
    return 'Let $name talk to Panda out loud?';
  }

  @override
  String get pandaConsentAgree => 'I agree';

  @override
  String get pandaConsentCancel => 'Not now';

  @override
  String pandaConsentWithdrawn(String name) {
    return 'Microphone turned off for $name.';
  }

  @override
  String get pandaConsentSaveFailed =>
      'We couldn’t save that. Please try again.';

  @override
  String get pandaConsentOutdated =>
      'This explanation has changed. Please update the app, then try again.';

  @override
  String get pandaChatAccessTitle => 'Panda chat access';

  @override
  String get pandaChatAccessEntrySubtitle =>
      'Review requests and choose which children can chat with Panda';

  @override
  String get pandaChatAccessIntro =>
      'Text chat is available only after a parent approves it for each child. You can revoke access at any time.';

  @override
  String get pandaChatParentOnly =>
      'Only a parent can change Panda chat access.';

  @override
  String get pandaChatAccessNotRequested => 'No request';

  @override
  String get pandaChatAccessPending => 'Waiting for your decision';

  @override
  String get pandaChatAccessApproved => 'Approved';

  @override
  String get pandaChatAccessRejected => 'Not approved';

  @override
  String get pandaChatAccessRevoked => 'Access revoked';

  @override
  String get pandaChatAccessApprove => 'Approve';

  @override
  String get pandaChatAccessReject => 'Reject';

  @override
  String get pandaChatAccessRevoke => 'Revoke access';

  @override
  String get pandaChatAccessSaveFailed =>
      'We couldn’t update Panda chat access. Please try again.';

  @override
  String get pandaChatAccessChecking => 'Checking with your grown-up…';

  @override
  String get pandaChatAccessPendingChild =>
      'Your request is waiting for a grown-up. Check back soon!';

  @override
  String get pandaChatAccessAskChild =>
      'Ask a grown-up to let you chat with Panda.';

  @override
  String get pandaChatAccessRejectedChild =>
      'Your grown-up did not approve this yet. You can ask again.';

  @override
  String get pandaChatAccessRevokedChild =>
      'Panda chat is turned off for now. You can ask your grown-up again.';

  @override
  String get pandaChatAccessRequestButton => 'Ask my grown-up';

  @override
  String get pandaChatAccessCheckAgain => 'Check again';

  @override
  String get pandaChatAccessRequestFailed =>
      'I couldn’t send that request. Please try again.';

  @override
  String get missionsUnfinishedTitle => 'Continue Your Missions';

  @override
  String get missionContinue => 'Continue';

  @override
  String missionFromDay(String date) {
    return 'From $date';
  }

  @override
  String get missionsHeroTitle => 'Ready for an adventure?';

  @override
  String get missionsHeroSubtitle =>
      'Finish a mission, earn stars and help your garden grow. You\'ve got this!';

  @override
  String get missionsProgressStart => 'Let\'s finish your first mission!';

  @override
  String get missionsProgressKeepGoing => 'Great start! Keep going!';

  @override
  String get missionsProgressAllDone => 'All done! Amazing work!';

  @override
  String missionsStarsEarned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stars earned',
      one: '1 star earned',
    );
    return '$_temp0';
  }

  @override
  String get missionsUnfinishedSubtitle => 'Pick up right where you left off.';

  @override
  String get missionsChoosePrompt => 'Choose a mission to begin.';

  @override
  String get missionsForYouTitle => 'Missions for You';

  @override
  String get missionsCompletedTitle => 'Completed';

  @override
  String missionMinutes(int count) {
    return '$count min';
  }

  @override
  String get missionTrackStart => 'Start';

  @override
  String get missionTrackSent => 'Sent';

  @override
  String get missionTrackDone => 'Done';

  @override
  String get missionCompleteTitle => 'Mission complete!';

  @override
  String missionStepLabel(int number) {
    return 'Step $number';
  }

  @override
  String get missionsChoiceTaken => 'You picked another mission today.';

  @override
  String get missionsStatDone => 'Done today';

  @override
  String get missionsStatStars => 'Stars today';

  @override
  String get missionsStatXp => 'XP today';

  @override
  String missionEarnBoth(int stars, int xp) {
    return 'Finish this mission to earn $stars stars and $xp XP.';
  }

  @override
  String missionEarnedBoth(int stars, int xp) {
    return 'You earned $stars stars and $xp XP!';
  }

  @override
  String get errorDailyAlreadySelected =>
      'You already picked today\'s mission. Finish that one first!';

  @override
  String get errorBirthDateRequired =>
      'Ask a grown-up to add your birthday to get daily missions.';

  @override
  String get errorBirthDateInvalid =>
      'Your birthday looks wrong. Ask a grown-up to fix it.';

  @override
  String get errorAgeRange => 'Daily missions are for ages 4 to 15.';

  @override
  String get errorMissionNotForAge =>
      'This mission was made for a different age. Pick one of today\'s missions!';

  @override
  String get createMissionRewardTitle => 'Reward for every approved mission';

  @override
  String createMissionRewardStars(int count) {
    return 'Approval reward: $count Stars';
  }

  @override
  String createMissionRewardXp(int count) {
    return 'Approval reward: $count XP';
  }

  @override
  String get createMissionRewardFixed =>
      'The reward is the same for every mission and is set by the app, so it cannot be changed here.';

  @override
  String get hubTabVideos => 'Videos';

  @override
  String get hubTabQuizzes => 'Quizzes';

  @override
  String get hubTabStories => 'Stories';

  @override
  String get hubTabShorts => 'Shorts';

  @override
  String get hubShortsEmpty => 'No Shorts to watch right now. Check back soon!';

  @override
  String get learnHubEntryTitle => 'Learn & play';

  @override
  String get quizzesUnavailable =>
      'Quizzes aren\'t ready yet. Please try again later.';

  @override
  String get interestsUnavailable =>
      'Video interests aren\'t ready yet. Please try again later.';

  @override
  String get interestsActiveTitle => 'Your topics (approved by your parent)';

  @override
  String get interestsActiveNone => 'No topics chosen yet.';

  @override
  String get interestsPendingChildTitle =>
      'You asked for (waiting for your parent)';

  @override
  String get interestsAskTitle => 'Ask for changes';

  @override
  String get hubMoreToExplore => 'More to explore';

  @override
  String get storiesEmpty => 'No stories yet. Check back soon!';

  @override
  String storyReadingTime(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min read',
      one: '1 min read',
    );
    return '$_temp0';
  }

  @override
  String get quizzesEmpty => 'No quizzes yet. Check back soon!';

  @override
  String quizQuestionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count questions',
      one: '1 question',
    );
    return '$_temp0';
  }

  @override
  String get quizDifficultyEasy => 'Easy';

  @override
  String get quizDifficultyMedium => 'Medium';

  @override
  String get quizDifficultyHard => 'Hard';

  @override
  String get quizStatusPending => 'To do';

  @override
  String get quizStatusInProgress => 'In progress';

  @override
  String get quizStatusAttempted => 'Tried';

  @override
  String get quizStatusPassed => 'Passed';

  @override
  String quizBestScore(int percent) {
    return 'Best: $percent%';
  }

  @override
  String quizPassMark(int percent) {
    return 'Pass mark: $percent%';
  }

  @override
  String get quizRewardPrefix => 'First pass earns';

  @override
  String quizRewardStars(int count) {
    return '$count Stars';
  }

  @override
  String quizRewardXp(int count) {
    return '$count XP';
  }

  @override
  String get quizStart => 'Start quiz';

  @override
  String get quizResume => 'Continue quiz';

  @override
  String get quizTryAgain => 'Try again';

  @override
  String get quizOnlyOnce => 'You have already taken this quiz.';

  @override
  String get quizHistoryTitle => 'Your tries';

  @override
  String quizQuestionOf(int current, int total) {
    return 'Question $current of $total';
  }

  @override
  String get quizPickOne => 'Choose one answer';

  @override
  String get quizPickMany => 'Choose all the right answers';

  @override
  String get quizNext => 'Next';

  @override
  String get quizPrevious => 'Back';

  @override
  String get quizSubmit => 'Finish quiz';

  @override
  String get quizLeaveTitle => 'Leave the quiz?';

  @override
  String get quizLeaveBody => 'Your answers on this try will be lost.';

  @override
  String get quizLeaveStay => 'Keep going';

  @override
  String get quizLeaveConfirm => 'Leave';

  @override
  String get quizChanged => 'This quiz was updated. Please start it again.';

  @override
  String get quizResultPassed => 'Great job!';

  @override
  String get quizResultTryAgain => 'Good try!';

  @override
  String quizScoreLine(int correct, int total) {
    return 'You got $correct of $total right';
  }

  @override
  String get quizCorrectLabel => 'Correct';

  @override
  String get quizIncorrectLabel => 'Incorrect';

  @override
  String get quizScoreLabel => 'Score';

  @override
  String quizEarned(int stars, int xp) {
    return 'You earned $stars Stars and $xp XP!';
  }

  @override
  String get quizRewardOnce =>
      'Rewards are given once, the first time you pass.';

  @override
  String quizNeedMore(int percent) {
    return 'You need $percent% to pass. You can try again!';
  }

  @override
  String get quizReviewTitle => 'Review your answers';

  @override
  String get quizYourAnswer => 'Your answer';

  @override
  String get quizRightAnswer => 'Right answer';

  @override
  String get quizReviewUnavailable =>
      'The quiz was updated, so the review is not available.';

  @override
  String get quizBackToLearn => 'Back to Learn';

  @override
  String get quizHome => 'Home';

  @override
  String get celebrationMission => 'Mission complete!';

  @override
  String get celebrationQuiz => 'Quiz complete!';

  @override
  String get celebrationVideo => 'Video done!';

  @override
  String get celebrationStory => 'Story finished!';

  @override
  String get celebrationGarden => 'Your garden is growing!';

  @override
  String get celebrationCheer => 'Great job! Keep going!';

  @override
  String get celebrationMissionPending =>
      'Your parent will check it, then your rewards arrive.';

  @override
  String get celebrationContinue => 'Continue';

  @override
  String get celebrationHome => 'Back to Home';

  @override
  String get celebrationMissionApproved => 'Mission approved!';

  @override
  String get celebrationMissionApprovedNote =>
      'Your parent approved it. Here are your rewards!';

  @override
  String levelXpToNext(int xp, int level) {
    return '$xp XP to Level $level';
  }

  @override
  String get levelMaxReached => 'You reached the top level!';

  @override
  String get achievementsLockedTitle => 'Keep going!';

  @override
  String achievementsProgress(int current, int target) {
    return '$current of $target';
  }

  @override
  String get celebrationLevelUp => 'Level up!';

  @override
  String get celebrationBadge => 'New badge!';

  @override
  String get rewardsTabHistory => 'History';

  @override
  String get rewardsHistoryEmpty => 'No finished requests yet.';

  @override
  String get rewardStatusFulfilled => 'Handed over';

  @override
  String get rewardStatusRejected => 'Declined';

  @override
  String get rewardStatusCancelled => 'Cancelled';

  @override
  String rewardHistoryRequested(String date) {
    return 'Requested $date';
  }

  @override
  String rewardHistoryDecided(String date) {
    return 'Decided $date';
  }

  @override
  String rewardHistoryFulfilled(String date) {
    return 'Handed over $date';
  }

  @override
  String rewardHistoryNote(String note) {
    return 'Note: $note';
  }

  @override
  String get rewardHistoryUnnamed => 'Reward';

  @override
  String get parentAchievementsTitle => 'Level and badges';

  @override
  String get parentBadgesEarnedTitle => 'Earned';

  @override
  String get parentNoBadgesEarned => 'No badges earned yet.';

  @override
  String get parentNoBadgesDefined => 'There are no badges to earn yet.';

  @override
  String parentBadgeEarnedOn(String date) {
    return 'Earned $date';
  }

  @override
  String get parentQuizHistoryTitle => 'Quizzes';

  @override
  String get parentQuizHistoryEmpty => 'No quizzes taken yet.';

  @override
  String get parentQuizNotPassed => 'Not passed';

  @override
  String get parentLevelUnavailable => 'No level yet.';

  @override
  String parentQuizScoreLine(int correct, int total) {
    return '$correct of $total right';
  }

  @override
  String get settingsHelpTitle => 'Help & Support';

  @override
  String get settingsHelpSubtitle =>
      'Frequently asked questions and safety guide';

  @override
  String get helpContactTitle => 'Contact support';

  @override
  String get helpContactBody =>
      'Questions, problems or privacy requests? Email us:';

  @override
  String get settingsDeleteAccount => 'Delete account';

  @override
  String get settingsDeleteAccountSubtitle =>
      'Remove personal data and sign out permanently';

  @override
  String get settingsDeleteConfirmTitle => 'Delete your account?';

  @override
  String get settingsDeleteConfirmBody =>
      'This permanently deletes your parent account and signs you out on every device. If no other parent is in your family, your family, child profiles, missions, rewards and task-proof photos are deleted too. If another parent remains, the family stays with them. This cannot be undone.';

  @override
  String get settingsDeletePasswordLabel => 'Enter your password to confirm';

  @override
  String get settingsDeleteAction => 'Delete permanently';

  @override
  String get settingsDeleteDone =>
      'Your account has been permanently deleted and you have been signed out.';

  @override
  String get settingsDeleteDoneCleanupPending =>
      'Your account has been deleted and you have been signed out. A few stored photos are still being removed; this finishes automatically.';

  @override
  String get settingsDeleteUnconfirmed =>
      'We couldn\'t confirm whether your account was deleted because the connection was lost. Check your connection, then tap Check status. Don\'t send the request again until you know.';

  @override
  String get settingsDeleteCheckStatus => 'Check status';

  @override
  String get settingsDeleteStillActive =>
      'Your account is still active. Nothing was deleted.';

  @override
  String get interestsTitle => 'Video interests';

  @override
  String get interestsParentSubtitle =>
      'Approved topics personalize this child\'s video feed.';

  @override
  String get interestsChildSubtitle =>
      'Active topics chosen by your parent. You can request changes below.';

  @override
  String get interestsPendingTitle => 'Pending child requests';

  @override
  String get interestsPendingBadge => 'Waiting for parent approval';

  @override
  String get interestsApproveAll => 'Approve requests';

  @override
  String get interestsRejectAll => 'Dismiss';

  @override
  String get interestsSave => 'Save interests';

  @override
  String get interestsRequestSave => 'Request these interests';

  @override
  String get interestsSaved => 'Interests updated';

  @override
  String get interestsRequestSent => 'Interest request sent to parent';

  @override
  String get interestsEmpty => 'No topics available yet.';

  @override
  String get interestsChildNotLinked =>
      'This child isn\'t linked to your account, so their topics can\'t be changed here.';

  @override
  String get interestsApproveHint =>
      'Approving replaces the current topics with the ones your child asked for.';

  @override
  String get interestsRequestPickOne => 'Pick at least one topic to ask for.';

  @override
  String get interestsParentActiveTitle => 'Approved topics';

  @override
  String get interestsParentChooseTitle => 'Choose topics';

  @override
  String get childLinkTitle => 'Link child device';

  @override
  String get childLinkSubtitle =>
      'Generate a short-lived, single-use code or QR payload for the child\'s device.';

  @override
  String get childLinkGenerate => 'Generate link code';

  @override
  String get childLinkCopy => 'Copy code';

  @override
  String get childLinkCopied => 'Link code copied';

  @override
  String childLinkExpires(int minutes, int seconds) {
    return 'Expires in ${minutes}m ${seconds}s';
  }

  @override
  String get childLinkExpired => 'Code expired. Generate a new one.';

  @override
  String get childLinkEnterTitle => 'Or link with a parent code';

  @override
  String get childLinkCodeHint => 'Enter 8-character code or QR link';

  @override
  String get childLinkConfirmTitle => 'Link this device?';

  @override
  String get childLinkConfirmBody =>
      'This connects this device to your child profile using the single-use code.';

  @override
  String get childLinkAction => 'Link device';

  @override
  String get pandaStateRequestingPermission =>
      'Checking microphone permission…';

  @override
  String get pandaStateInitializing => 'Getting Panda’s ears ready…';

  @override
  String get pandaErrorMicPermanentlyDenied =>
      'Microphone permission is turned off in phone settings. You can type to me instead!';

  @override
  String get pandaErrorListenTimeout =>
      'I didn’t hear anything in time. Tap Talk to try again, or type to me!';

  @override
  String get pandaErrorSpeechFailed =>
      'Something went wrong with listening. You can try again or type to me!';

  @override
  String videoDurationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String videoDurationMinutesSeconds(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String videoDurationSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String approvalsVideoTime(String duration) {
    return '$duration video';
  }

  @override
  String approvalsApprovedToastVideo(
    String name,
    int stars,
    int xp,
    String duration,
  ) {
    return 'Approved! $name earned $stars stars, $xp XP and $duration of video time.';
  }

  @override
  String approvalsApprovedToastCapped(
    String name,
    int stars,
    int xp,
    String granted,
    String offered,
  ) {
    return 'Approved! $name earned $stars stars, $xp XP and $granted of video time. The daily video limit reduced it from $offered.';
  }

  @override
  String approvalsApprovedToastNoVideo(String name, int stars, int xp) {
    return 'Approved! $name earned $stars stars and $xp XP. No video time was added: the daily video limit is reached, or this repeating mission already earned video time today.';
  }

  @override
  String get missionVideoReward => 'Video time earned';

  @override
  String get missionVideoRewardHint =>
      'Added to your child\'s video time when you approve this mission. The daily video limit still applies.';

  @override
  String missionVideoRewardStandard(String duration) {
    return '$duration (standard)';
  }

  @override
  String get rewardsMyRequestsEmpty =>
      'You haven\'t asked for a reward yet. When you have enough stars, choose a reward above and ask a grown-up.';

  @override
  String get pandaOpenSettings => 'Open Settings';

  @override
  String get settingsPrivacyPolicy => 'Privacy Policy';

  @override
  String get settingsTermsOfService => 'Terms of Service';

  @override
  String get guideWelcomeTitle => 'Welcome to BALKAVACH! 👋';

  @override
  String get guideWelcomeBody =>
      'Let\'s help you get familiar with the app and its features.';

  @override
  String get guideWelcomeCardTitle => 'Take a quick tour';

  @override
  String get guideWelcomeCardBodyParent =>
      'Learn about navigation, notifications, missions and Panda.';

  @override
  String get guideWelcomeCardBodyChild =>
      'See where your missions, rewards, videos and Panda live.';

  @override
  String get guideStartTour => 'Start Tour';

  @override
  String get guideMaybeLater => 'Maybe Later';

  @override
  String get guideNext => 'Next';

  @override
  String get guideBack => 'Back';

  @override
  String get guideSkip => 'Skip tour';

  @override
  String get guideDone => 'Done';

  @override
  String guideStepCounter(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get guideTourLabel => 'Guided tour';

  @override
  String get guideAppGuideTitle => 'App Guide';

  @override
  String get guideAppGuideBodyParent =>
      'Replay the tour of the Parent Hub any time.';

  @override
  String get guideAppGuideBodyChild => 'Want to see the tour again?';

  @override
  String get guideReplayParent => 'Replay Parent tour';

  @override
  String get guideReplayChild => 'Watch the tour again';

  @override
  String get guideParentStep1Title => 'Notifications';

  @override
  String get guideParentStep1Body =>
      'Updates about mission submissions, reward requests and your account appear here. The badge shows how many are unread. You can filter them by type and mark all as read.';

  @override
  String get guideParentStep2Title => 'Settings';

  @override
  String get guideParentStep2Body =>
      'Change the language and time zone, choose which notifications you get and set quiet hours, invite family, or delete your account. Panda permissions are here too: your child can chat with Panda only after you approve, and in Talk to Panda: microphone you choose which children may talk to Panda out loud.';

  @override
  String get guideParentStep3Title => 'Sign out';

  @override
  String get guideParentStep3Body =>
      'Signs you out of this device straight away.';

  @override
  String get guideParentStep4Title => 'Create your family';

  @override
  String get guideParentStep4Body =>
      'Name your family to start adding children and missions.';

  @override
  String get guideParentStep5Title => 'Approvals';

  @override
  String get guideParentStep5Body =>
      'When your child finishes a mission, review their photo or note here. Approve it, ask them to try again, or decline. Stars, XP and video time are given only after you approve.';

  @override
  String get guideParentStep6Title => 'Rewards';

  @override
  String get guideParentStep6Body =>
      'Create rewards your child can ask for with stars. Approve or decline their requests, mark rewards as given, and see the history.';

  @override
  String get guideParentStep7Title => 'Weekly reports';

  @override
  String get guideParentStep7Body =>
      'See each child\'s week: missions, categories and streaks. You can share or copy a report.';

  @override
  String get guideParentStep8Title => 'Add a child';

  @override
  String get guideParentStep8Body =>
      'Create a profile for each child. From a child\'s profile you can set their sign-in details, create a one-time link code for their own device, see their video history and manage devices.';

  @override
  String get guideParentStep9Title => 'Start child mode';

  @override
  String get guideParentStep9Body =>
      'Hand this phone to your child. To come back, use Parent Gate and sign in with your email and password.';

  @override
  String get guideParentStep10Title => 'New mission';

  @override
  String get guideParentStep10Body =>
      'Create a mission: pick an idea or write your own, choose a child or everyone, a due date, stars, XP and video time. You can also ask your child to watch a video first. Your child also gets daily mission choices.';

  @override
  String get guideParentStep11Title => 'Help & App Guide';

  @override
  String get guideParentStep11Body =>
      'Replay this tour and read answers to common questions any time from Settings, then Help & Support.';

  @override
  String get guideChildStep1Title => 'Home';

  @override
  String get guideChildStep1Body => 'Your videos live here.';

  @override
  String get guideChildStep2Title => 'Video time';

  @override
  String get guideChildStep2Body =>
      'This shows how much video time you have left. Approved missions add more.';

  @override
  String get guideChildStep3Title => 'Learn';

  @override
  String get guideChildStep3Body =>
      'Tap Videos, Quizzes or Shorts to learn something new. Try a quiz!';

  @override
  String get guideChildStep4Title => 'Missions';

  @override
  String get guideChildStep4Body =>
      'Pick a mission, do it, then send a photo or a note. When a grown-up says yes, you get stars and video time.';

  @override
  String get guideChildStep5Title => 'Rewards';

  @override
  String get guideChildStep5Body =>
      'Use your stars to ask for rewards. Your badges are here too.';

  @override
  String get guideChildStep6Title => 'Garden';

  @override
  String get guideChildStep6Body =>
      'Your garden grows when your missions are approved.';

  @override
  String get guideChildStep7Title => 'Profile';

  @override
  String get guideChildStep7Body =>
      'See your level and stars, and change the language.';

  @override
  String get guideChildStep8Title => 'Talk to Panda';

  @override
  String get guideChildStep8Body =>
      'Tap Panda to chat by typing or by holding the microphone. A grown-up has to say yes before you can chat. On the mission screens, tap Panda to hear another line.';

  @override
  String get guideChildStep9Title => 'Messages';

  @override
  String get guideChildStep9Body =>
      'The bell shows your news, like when a mission is approved.';

  @override
  String get guideChildStep10Title => 'Grown-ups only';

  @override
  String get guideChildStep10Body => 'This button is for grown-ups.';

  @override
  String get guideChildStep11Title => 'See this again';

  @override
  String get guideChildStep11Body =>
      'You can watch this tour again from your Profile.';

  @override
  String get crashReportsTitle => 'Send crash reports';

  @override
  String get crashReportsSubtitle =>
      'Optional. Helps us find and fix app crashes. Off unless you turn it on.';

  @override
  String get crashReportsUnavailable =>
      'Crash reporting is not set up in this version of the app.';

  @override
  String get crashReportsWhatIsSent => 'What is sent';

  @override
  String get crashReportsDetails =>
      'When the app crashes or hits an unexpected error, a report is sent to Firebase Crashlytics, a Google service. It contains the error, the place in the app\'s code where it happened, the app version, the phone model and Android version, and a random installation ID. Reports do not include names, email addresses, passwords, sign-in codes, photos, voice recordings or anything your child types; error text is filtered on the phone before it is sent.';

  @override
  String get crashReportsScope =>
      'This choice applies to this phone only, including Child Mode on it. Turning it off stops new reports and deletes reports that have not been sent yet.';

  @override
  String get crashReportsTurnedOn => 'Crash reports turned on.';

  @override
  String get crashReportsTurnedOff => 'Crash reports turned off.';

  @override
  String get crashReportsSaveFailed =>
      'Could not change this setting. Please try again.';

  @override
  String get crashReportsTestCrash => 'Send test crash (test build only)';

  @override
  String get crashReportsTestNonFatal =>
      'Send test non-fatal (test build only)';

  @override
  String get crashReportsTestNonFatalSent => 'Test non-fatal report recorded.';

  @override
  String get videoPermissionRequest => 'Request Parent Permission';

  @override
  String get videoPermissionSubmitting => 'Sending request...';

  @override
  String get videoPermissionSent => 'Your request was sent to your parent.';

  @override
  String get videoPermissionFailed =>
      'Could not send the request. Please try again.';

  @override
  String get videoPermissionPending => 'Pending';

  @override
  String get videoPermissionApproved => 'Approved · watch with a grown-up';

  @override
  String get videoPermissionRejected => 'Not approved';

  @override
  String get videoPermissionApprove => 'Approve';

  @override
  String get videoPermissionReject => 'Reject';

  @override
  String get permissionsSafetyTitle => 'Permissions & Safety';

  @override
  String get videoRequestsTitle => 'Video Requests';

  @override
  String get videoRequestsSupervisedNote =>
      'Approval is for this video and child only. A grown-up must watch together; YouTube stays off in Child Mode.';

  @override
  String get videoRequestsEmpty => 'No video requests yet.';

  @override
  String get videoRequestsDecisionSaved => 'Video request updated.';

  @override
  String get videoRequestsSaveFailed =>
      'Could not update this request. Please try again.';

  @override
  String get feedAccessTitle => 'Video & Shorts access';

  @override
  String get feedAccessParentDescription =>
      'Approve video and Shorts access once for this child. Your child can then watch eligible content without requesting daily approval. You can turn access off at any time.';

  @override
  String get feedAccessSafetyNote =>
      'Only content that passes BALKAVACH\'s safety checks is shown, and the daily video time still applies. YouTube stays off in Child Mode.';

  @override
  String get feedAccessVideos => 'Video Feed Access';

  @override
  String get feedAccessShorts => 'Shorts Feed Access';

  @override
  String get feedAccessStatusEnabled => 'Enabled';

  @override
  String get feedAccessStatusDisabled => 'Disabled';

  @override
  String get feedAccessStatusPending => 'Awaiting approval';

  @override
  String feedAccessRequestBanner(String name) {
    return '$name asked for video and Shorts access.';
  }

  @override
  String get feedAccessSaved => 'Video access updated.';

  @override
  String get feedAccessSaveFailed =>
      'Could not update video access. Please try again.';

  @override
  String get feedAccessUnavailable =>
      'Video access settings are not available yet.';

  @override
  String get feedAccessChildTitleVideos => 'Videos need your parent\'s OK';

  @override
  String get feedAccessChildTitleShorts => 'Shorts need your parent\'s OK';

  @override
  String get feedAccessChildTitleBoth =>
      'Videos and Shorts need your parent\'s OK';

  @override
  String get feedAccessChildDescription =>
      'Ask your parent to enable video access. Once approved, you won\'t need to ask every day.';

  @override
  String get feedAccessChildPending =>
      'Your request is waiting for your parent.';

  @override
  String get feedAccessChildOff =>
      'Your parent has turned this off. You can ask again later.';

  @override
  String get pandaAccessTitle => 'Panda Access';

  @override
  String get pandaAccessChat => 'Panda Chat';

  @override
  String get pandaAccessVoice => 'Panda Voice Conversation';

  @override
  String get pandaAccessText => 'Panda Text Interaction';

  @override
  String get pandaAccessSpeechRecognition => 'Panda Speech Recognition';

  @override
  String get pandaAccessConsentNote =>
      'Speech recognition still follows the separate parent consent and privacy settings.';

  @override
  String get pandaAccessSaved => 'Panda access updated.';

  @override
  String get pandaAccessSaveFailed =>
      'Could not update Panda access. Please try again.';

  @override
  String get pandaChatDisabledMessage =>
      'Panda is turned off for this profile. Ask your parent for help.';

  @override
  String get pandaTextDisabledMessage =>
      'Panda text interaction is turned off. Ask your parent for help.';

  @override
  String get pandaVoiceDisabledMessage =>
      'Panda voice conversation is turned off. Ask your parent for help.';

  @override
  String get pandaSpeechDisabledMessage =>
      'Panda speech recognition is turned off. Ask your parent for help.';

  @override
  String get childYouTubeDisabledTitle =>
      'YouTube videos are paused in Child Mode';

  @override
  String get childYouTubeDisabledBody =>
      'Ask a grown-up to watch this video with you. YouTube\'s player can show ads, so it stays off when you are using Child Mode.';

  @override
  String get notifCatUnread => 'Unread';

  @override
  String get notifCatApprovals => 'Approvals';

  @override
  String get notifCatActivities => 'Activities';

  @override
  String get notifMarkOneRead => 'Mark as read';

  @override
  String get parentActivityTitle => 'Child Activity';

  @override
  String get parentActivitySubtitle =>
      'Missions, video activity, rewards and requests';

  @override
  String get parentActivityAllChildren => 'All children';

  @override
  String get parentActivityCatPermissions => 'Permissions';

  @override
  String get parentActivityEmpty => 'No child activity yet.';

  @override
  String get parentActivityViewHistory => 'Activity';

  @override
  String get parentActivityLoadMore => 'Load more';

  @override
  String get guideParentTourActivityTitle => 'Child activity';

  @override
  String get guideParentTourActivityBody =>
      'Track missions, video activity, rewards and requests for each child here.';

  @override
  String get guideParentTourVideoControlsTitle => 'Video & Shorts controls';

  @override
  String get guideParentTourVideoControlsBody =>
      'Open a child profile to approve video and Shorts access once, and switch either ON or OFF anytime.';

  @override
  String get parentPinLabel => 'PIN';

  @override
  String get parentPinForgot => 'Forgot PIN?';

  @override
  String get parentPinRecoverySent =>
      'If a recovery account is available, PIN recovery instructions were sent.';

  @override
  String get parentPinEnterSixDigits => 'Enter a six-digit PIN';

  @override
  String get parentPinCreateTitle => 'Create Parent PIN';

  @override
  String get parentPinCreateBody => 'Enter a six-digit PIN.';

  @override
  String get parentPinConfirmTitle => 'Confirm Parent PIN';

  @override
  String get parentPinConfirmBody => 'Enter the same PIN again.';

  @override
  String get parentPinMismatch => 'PINs do not match. Try again.';

  @override
  String get parentPinSaveFailed => 'Could not save the PIN. Try again.';

  @override
  String get parentPinResetTitle => 'Reset Parent PIN';

  @override
  String get parentPinResetCreate => 'Create new Parent PIN';

  @override
  String get parentPinResetConfirm => 'Confirm new Parent PIN';

  @override
  String get parentPinResetDone => 'Parent PIN reset successfully.';

  @override
  String get parentPinResetInvalid =>
      'This PIN reset link is invalid or expired.';

  @override
  String get parentPinResetToSignIn => 'Continue to sign in';

  @override
  String get parentPinKeypad => 'Six-digit PIN keypad';

  @override
  String parentPinDigitsEntered(int count) {
    return 'PIN digits entered: $count of 6';
  }

  @override
  String get parentPinBackspace => 'Backspace';

  @override
  String get parentPinClear => 'Clear PIN';

  @override
  String get parentPinIncorrect => 'PIN is incorrect.';

  @override
  String get parentPinSignInIncorrect => 'Email or PIN is incorrect.';

  @override
  String get parentPinTooEasy =>
      'This PIN is too easy to guess. Choose a different one.';

  @override
  String get parentPinTooManyAttempts =>
      'Too many attempts. Please wait a few minutes and try again.';
}
