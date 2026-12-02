import '../domain/guide_models.dart';

/// Target ids shared by the tours and the widgets they point at.
abstract final class GuideTargets {
  static const notificationsBell = 'notifications.bell';
  static const parentSettings = 'parent.settings';
  static const parentSignOut = 'parent.signOut';
  static const familyCreate = 'family.create';
  static const parentApprovals = 'parent.approvals';
  static const parentRewards = 'parent.rewards';
  static const parentReports = 'parent.reports';
  static const parentActivity = 'parent.activity';
  static const childrenAdd = 'children.add';
  static const childProfileCard = 'child.profile.card';

  /// The "Start child mode" button of the first child card only.
  static const childStart = 'child.start';
  static const missionsNew = 'missions.new';

  static const childNavHome = 'child.nav.home';
  static const childNavMissions = 'child.nav.missions';
  static const childNavRewards = 'child.nav.rewards';
  static const childNavGarden = 'child.nav.garden';
  static const childNavProfile = 'child.nav.profile';
  static const allowanceCard = 'watch.allowance.card';
  static const learnHub = 'watch.learnHub';
  static const pandaTalk = 'panda.talk.open';
  static const parentGate = 'parentGate';

  /// Child navigation ids in tab order (Home, Missions, Rewards, Garden,
  /// Profile), used for both the bottom bar and the rail.
  static const childNav = [
    childNavHome,
    childNavMissions,
    childNavRewards,
    childNavGarden,
    childNavProfile,
  ];
}

/// Parent Hub tour, steps P1–P11 of the Phase 5 specification. Steps whose
/// target is not on screen (no family yet, no children) are skipped.
final parentTourSteps = <GuideStep>[
  GuideStep(
    id: 'p1',
    target: GuideTargets.notificationsBell,
    title: (l) => l.guideParentStep1Title,
    body: (l) => l.guideParentStep1Body,
  ),
  GuideStep(
    id: 'p2',
    target: GuideTargets.parentSettings,
    title: (l) => l.guideParentStep2Title,
    body: (l) => l.guideParentStep2Body,
  ),
  GuideStep(
    id: 'p3',
    target: GuideTargets.parentSignOut,
    title: (l) => l.guideParentStep3Title,
    body: (l) => l.guideParentStep3Body,
  ),
  GuideStep(
    id: 'p4',
    target: GuideTargets.familyCreate,
    title: (l) => l.guideParentStep4Title,
    body: (l) => l.guideParentStep4Body,
  ),
  GuideStep(
    id: 'p5',
    target: GuideTargets.parentApprovals,
    title: (l) => l.guideParentStep5Title,
    body: (l) => l.guideParentStep5Body,
  ),
  GuideStep(
    id: 'p6',
    target: GuideTargets.parentRewards,
    title: (l) => l.guideParentStep6Title,
    body: (l) => l.guideParentStep6Body,
  ),
  GuideStep(
    id: 'p7',
    target: GuideTargets.parentReports,
    title: (l) => l.guideParentStep7Title,
    body: (l) => l.guideParentStep7Body,
  ),
  GuideStep(
    id: 'p7b',
    target: GuideTargets.parentActivity,
    title: (l) => l.guideParentTourActivityTitle,
    body: (l) => l.guideParentTourActivityBody,
  ),
  GuideStep(
    id: 'p8',
    target: GuideTargets.childrenAdd,
    title: (l) => l.guideParentStep8Title,
    body: (l) => l.guideParentStep8Body,
  ),
  GuideStep(
    id: 'p8b',
    target: GuideTargets.childProfileCard,
    title: (l) => l.guideParentTourVideoControlsTitle,
    body: (l) => l.guideParentTourVideoControlsBody,
  ),
  GuideStep(
    id: 'p9',
    target: GuideTargets.childStart,
    title: (l) => l.guideParentStep9Title,
    body: (l) => l.guideParentStep9Body,
  ),
  GuideStep(
    id: 'p10',
    target: GuideTargets.missionsNew,
    title: (l) => l.guideParentStep10Title,
    body: (l) => l.guideParentStep10Body,
  ),
  GuideStep(
    id: 'p11',
    target: GuideTargets.parentSettings,
    title: (l) => l.guideParentStep11Title,
    body: (l) => l.guideParentStep11Body,
  ),
];

/// Child Mode tour, steps C1–C11 of the Phase 5 specification.
final childTourSteps = <GuideStep>[
  GuideStep(
    id: 'c1',
    target: GuideTargets.childNavHome,
    title: (l) => l.guideChildStep1Title,
    body: (l) => l.guideChildStep1Body,
  ),
  GuideStep(
    id: 'c2',
    target: GuideTargets.allowanceCard,
    title: (l) => l.guideChildStep2Title,
    body: (l) => l.guideChildStep2Body,
  ),
  GuideStep(
    id: 'c3',
    target: GuideTargets.learnHub,
    title: (l) => l.guideChildStep3Title,
    body: (l) => l.guideChildStep3Body,
  ),
  GuideStep(
    id: 'c4',
    target: GuideTargets.childNavMissions,
    title: (l) => l.guideChildStep4Title,
    body: (l) => l.guideChildStep4Body,
  ),
  GuideStep(
    id: 'c5',
    target: GuideTargets.childNavRewards,
    title: (l) => l.guideChildStep5Title,
    body: (l) => l.guideChildStep5Body,
  ),
  GuideStep(
    id: 'c6',
    target: GuideTargets.childNavGarden,
    title: (l) => l.guideChildStep6Title,
    body: (l) => l.guideChildStep6Body,
  ),
  GuideStep(
    id: 'c7',
    target: GuideTargets.childNavProfile,
    title: (l) => l.guideChildStep7Title,
    body: (l) => l.guideChildStep7Body,
  ),
  GuideStep(
    id: 'c8',
    target: GuideTargets.pandaTalk,
    title: (l) => l.guideChildStep8Title,
    body: (l) => l.guideChildStep8Body,
  ),
  GuideStep(
    id: 'c9',
    target: GuideTargets.notificationsBell,
    title: (l) => l.guideChildStep9Title,
    body: (l) => l.guideChildStep9Body,
  ),
  GuideStep(
    id: 'c10',
    target: GuideTargets.parentGate,
    title: (l) => l.guideChildStep10Title,
    body: (l) => l.guideChildStep10Body,
  ),
  GuideStep(
    id: 'c11',
    target: GuideTargets.childNavProfile,
    title: (l) => l.guideChildStep11Title,
    body: (l) => l.guideChildStep11Body,
  ),
];
