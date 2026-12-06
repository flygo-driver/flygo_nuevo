import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flygo_nuevo/servicios/flygo_storage.dart';

class EvidenciaSeguridadService {
  EvidenciaSeguridadService._();

  static String storagePathParaViaje(String viajeId) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final vid = viajeId.trim();
    if (uid.isEmpty || vid.isEmpty) return '';
    return 'evidencias_viajes/$vid/$uid.mp4';
  }

  static Future<void> subirVideoYRegistrar({
    required String viajeId,
    required File videoFile,
    required double duracionSegundos,
    void Function(double progress)? onProgress,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('Inicia sesión para enviar evidencia.');
    }

    final path = storagePathParaViaje(viajeId);
    if (path.isEmpty) {
      throw Exception('Viaje inválido.');
    }

    final ref = FlygoStorage.instance.ref(path);
    final upload = ref.putFile(
      videoFile,
      SettableMetadata(contentType: 'video/mp4'),
    );

    StreamSubscription<TaskSnapshot>? sub;
    if (onProgress != null) {
      sub = upload.snapshotEvents.listen((snap) {
        final total = snap.totalBytes;
        if (total > 0) {
          onProgress(snap.bytesTransferred / total);
        }
      });
    }

    try {
      await upload;
    } finally {
      await sub?.cancel();
    }

    final urlVideo = await ref.getDownloadURL();

    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('registrarEvidenciaSeguridad');
    await callable.call(<String, dynamic>{
      'viajeId': viajeId.trim(),
      'storagePath': path,
      'urlVideo': urlVideo,
      'duracionSegundos': duracionSegundos,
      'consentimientoLey17213': true,
    });
  }
}
