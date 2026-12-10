/// Libellés, icônes et noms proposés liés au sport.
library;

import 'package:flutter/material.dart';

import '../domain/domain.dart';
import 'l10n/app_text.dart';

/// Libellé du sport.
String sportLabel(AppText t, Sport sport) => switch (sport) {
  Sport.run => t.sportRun,
  Sport.ride => t.sportRide,
  Sport.walk => t.sportWalk,
  Sport.hike => t.sportHike,
  Sport.other => t.sportOther,
};

/// Icône du sport.
IconData sportIcon(Sport sport) => switch (sport) {
  Sport.run => Icons.directions_run,
  Sport.ride => Icons.directions_bike,
  Sport.walk => Icons.directions_walk,
  Sport.hike => Icons.hiking,
  Sport.other => Icons.sports,
};

/// Vrai si le sport s'affiche en vitesse (km/h) plutôt qu'en allure (min/km) : vélo, et autre
/// (sport inconnu : la vitesse convient à tout, l'allure surtout à la course et à la marche).
bool showsSpeed(Sport sport) => sport == Sport.ride || sport == Sport.other;

/// Moment de la journée d'après l'heure locale : matin (5 h–11 h), midi (11 h–14 h),
/// après-midi (14 h–18 h), soir (18 h–22 h), nuit sinon.
String dayMoment(DateTime local) => switch (local.hour) {
  >= 5 && < 11 => 'morning',
  >= 11 && < 14 => 'noon',
  >= 14 && < 18 => 'afternoon',
  >= 18 && < 22 => 'evening',
  _ => 'night',
};

/// Nom proposé : « Course du matin », « Vélo du soir »… d'après le sport et l'heure locale
/// du départ.
String proposedName(AppText t, Sport sport, DateTime start) =>
    t.activityName(sport.name, dayMoment(start.toLocal()));
