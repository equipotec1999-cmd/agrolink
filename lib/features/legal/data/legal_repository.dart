import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Aviso de privacidad o Términos, tal como los publica la API (un solo texto para
/// la app y para la web, así no se desincronizan).
class LegalDoc {
  const LegalDoc({required this.doc, required this.title, required this.version, required this.markdown});
  final String doc; // 'privacidad' | 'terminos'
  final String title;
  final String version;
  final String markdown;
}

class LegalRepository {
  LegalRepository(this._client);
  final ApiClient _client;

  Future<LegalDoc> fetch(String doc) async {
    final r = await _client.get('/legal/$doc') as Map<String, dynamic>;
    final d = r['data'] as Map<String, dynamic>;
    return LegalDoc(
      doc: '${d['doc']}',
      title: '${d['title']}',
      version: '${d['version']}',
      markdown: '${d['markdown']}',
    );
  }

  /// Acepta la versión vigente (cuentas creadas antes de que existieran o tras un cambio).
  Future<void> accept(String version) async {
    await _client.post('/me/accept-terms', body: {'version': version});
  }

  /// Elimina la cuenta propia (pide la contraseña).
  Future<void> deleteAccount(String password) async {
    await _client.post('/me/delete', body: {'password': password});
  }
}

final legalRepositoryProvider = Provider<LegalRepository>((ref) => LegalRepository(ref.watch(apiClientProvider)));

final legalDocProvider = FutureProvider.autoDispose.family<LegalDoc, String>(
  (ref, doc) => ref.watch(legalRepositoryProvider).fetch(doc),
);
