/// What `lireTableauAdmin` answers. Every figure is counted on the server.
class AdminDashboard {
  const AdminDashboard({
    this.candidatures = 0,
    this.aApprouver = 0,
    this.signalements = 0,
    this.validees = 0,
    this.brouillons = 0,
    this.comptes = 0,
    this.ia = const AiState(),
    this.cuisines = const [],
    this.journal = const [],
  });

  final int candidatures;

  /// Notes and recipes sent by cooks, waiting for the admin.
  final int aApprouver;
  final int signalements;
  final int validees;
  final int brouillons;
  final int comptes;
  final AiState ia;
  final List<CuisineFigures> cuisines;
  final List<JournalLine> journal;

  factory AdminDashboard.fromMap(Map<Object?, Object?> map) => AdminDashboard(
    candidatures: _int(map['candidatures']),
    aApprouver: _int(map['aApprouver']),
    signalements: _int(map['signalements']),
    validees: _int(map['validees']),
    brouillons: _int(map['brouillons']),
    comptes: _int(map['comptes']),
    ia: AiState.fromMap(map['ia']),
    cuisines: [for (final c in _maps(map['cuisines'])) CuisineFigures.fromMap(c)],
    journal: [for (final j in _maps(map['journal'])) JournalLine.fromMap(j)],
  );
}

/// The server switch read by every AI call, and the day's consumption.
class AiState {
  const AiState({
    this.agentActif = true,
    this.plafondIaParJour = 0,
    this.aujourdhui = 0,
    this.nouveaux = 0,
    this.hier = 0,
  });

  final bool agentActif;
  final int plafondIaParJour;
  final int aujourdhui;

  /// Calls made today by accounts younger than a day: they share half of the ceiling.
  final int nouveaux;
  final int hier;

  /// Share of today's ceiling already used, from 0 to 1.
  double get used => plafondIaParJour <= 0 ? 1 : (aujourdhui / plafondIaParJour).clamp(0, 1).toDouble();

  @override
  bool operator ==(Object other) =>
      other is AiState &&
      other.agentActif == agentActif &&
      other.plafondIaParJour == plafondIaParJour &&
      other.aujourdhui == aujourdhui &&
      other.nouveaux == nouveaux &&
      other.hier == hier;

  @override
  int get hashCode => Object.hash(agentActif, plafondIaParJour, aujourdhui, nouveaux, hier);

  factory AiState.fromMap(Object? value) {
    final map = value is Map ? value : const {};
    return AiState(
      agentActif: map['agentActif'] != false,
      plafondIaParJour: _int(map['plafondIaParJour']),
      aujourdhui: _int(map['aujourdhui']),
      nouveaux: _int(map['nouveaux']),
      hier: _int(map['hier']),
    );
  }
}

class CuisineFigures {
  const CuisineFigures({
    required this.id,
    required this.nom,
    this.drapeau = '',
    this.actif = true,
    this.ressources = 0,
    this.personnes = const [],
    this.validees = 0,
    this.brouillons = 0,
    this.signalements = 0,
  });

  final String id;
  final String nom;
  final String drapeau;
  final bool actif;
  final int ressources;

  /// The cooks of this cuisine.
  final List<({String uid, String nom})> personnes;
  final int validees;
  final int brouillons;
  final int signalements;

  factory CuisineFigures.fromMap(Map<Object?, Object?> map) => CuisineFigures(
    id: '${map['id'] ?? ''}',
    nom: '${map['nom'] ?? map['id'] ?? ''}',
    drapeau: '${map['drapeau'] ?? ''}',
    actif: map['actif'] != false,
    ressources: _int(map['ressources']),
    personnes: [for (final p in _maps(map['personnes'])) (uid: '${p['uid'] ?? ''}', nom: '${p['nom'] ?? ''}')],
    validees: _int(map['validees']),
    brouillons: _int(map['brouillons']),
    signalements: _int(map['signalements']),
  );
}

/// One action of the admin, as `journalAdmin` keeps it.
class JournalLine {
  const JournalLine({required this.action, this.cible = '', this.details = const {}, this.auteurNom = '', this.creeLe});

  final String action;
  final String cible;
  final Map<Object?, Object?> details;
  final String auteurNom;
  final DateTime? creeLe;

  factory JournalLine.fromMap(Map<Object?, Object?> map) => JournalLine(
    action: '${map['action'] ?? ''}',
    cible: '${map['cible'] ?? ''}',
    details: map['details'] is Map ? map['details']! as Map : const {},
    auteurNom: '${map['auteurNom'] ?? ''}',
    creeLe: DateTime.tryParse('${map['creeLe'] ?? ''}')?.toLocal(),
  );
}

int _int(Object? value) => value is num ? value.toInt() : 0;

List<Map<Object?, Object?>> _maps(Object? value) =>
    value is List ? value.whereType<Map<Object?, Object?>>().toList() : const [];
