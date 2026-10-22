// Ambil foto bukti (transfer, nota, faktur) dari kamera atau galeri. Mengembalikan path file, atau null bila batal.
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'kit.dart';

Future<String?> ambilFotoBukti(BuildContext context, {String judul = 'Foto bukti'}) async {
  final sumber = await showGkSheet<ImageSource>(
    context,
    title: judul,
    builder: (context) => GkList(children: [
      GkTile(
        leading: const IconBox(Icons.photo_camera_rounded, soft: Soft.red),
        title: 'Kamera',
        onTap: () => Navigator.pop(context, ImageSource.camera),
      ),
      GkTile(
        leading: const IconBox(Icons.photo_library_rounded, soft: Soft.sky),
        title: 'Galeri / screenshot',
        onTap: () => Navigator.pop(context, ImageSource.gallery),
      ),
    ]),
  );
  if (sumber == null) return null;
  try {
    final f = await ImagePicker().pickImage(source: sumber, imageQuality: 70, maxWidth: 1600);
    return f?.path;
  } catch (e) {
    if (context.mounted) toast(context, 'Foto tidak bisa diambil: $e');
    return null;
  }
}
