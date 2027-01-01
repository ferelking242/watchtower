import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns GoTrue errors into short French messages without leaking details.
String authErrorMessage(Object error) {
  if (error is AuthException &&
      error.message.toLowerCase().contains('code verifier')) {
    return 'Ce lien de connexion a expiré. Recommence la connexion.';
  }
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'Email ou mot de passe incorrect.',
      'email_not_confirmed' =>
        'Confirme ton adresse email avant de te connecter.',
      'user_already_exists' || 'email_exists' =>
        'Un compte existe déjà avec cette adresse email.',
      'weak_password' => 'Choisis un mot de passe plus solide.',
      'over_email_send_rate_limit' =>
        'Trop d’emails envoyés. Réessaie dans quelques minutes.',
      'over_request_rate_limit' =>
        'Trop de tentatives. Réessaie dans quelques minutes.',
      'provider_disabled' =>
        'Ce fournisseur n’est pas encore activé sur Watchtower.',
      'signup_disabled' =>
        'Les inscriptions sont temporairement fermées.',
      'same_password' =>
        'Le nouveau mot de passe doit être différent de l’ancien.',
      'session_not_found' || 'refresh_token_not_found' =>
        'Ta session a expiré. Reconnecte-toi.',
      'flow_state_not_found' ||
      'flow_state_expired' ||
      'bad_oauth_state' ||
      'bad_code_verifier' ||
      'invalid_grant' =>
        'Ce lien de connexion a expiré. Recommence la connexion.',
      'oauth_callback_error' =>
        'Le fournisseur a refusé la connexion. Réessaie.',
      _ => 'Connexion impossible. Réessaie dans un instant.',
    };
  }
  if (error is TimeoutException) {
    return 'La connexion a pris trop de temps. Réessaie.';
  }
  if (error is SocketException || error is HttpException) {
    return 'Pas de connexion internet. Vérifie ton réseau.';
  }
  return 'Une erreur est survenue. Réessaie dans un instant.';
}
