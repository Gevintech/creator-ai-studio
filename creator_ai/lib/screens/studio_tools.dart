import 'package:flutter/material.dart';

import '../data/models.dart';
import '../services/api.dart';
import '../services/photo.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Photo attach + AI prompt enhance, shared by the image and video studios.
mixin StudioTools<T extends StatefulWidget> on State<T> {
  TextEditingController get promptController;
  MediaType get studioType;

  PickedPhoto? photo;
  bool enhancing = false;

  Future<void> pickPhoto() async {
    try {
      final p = await PhotoService.pick();
      if (p != null && mounted) setState(() => photo = p);
    } on PhotoError catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, 'Could not open your photos.');
    }
  }

  void removePhoto() => setState(() => photo = null);

  Future<void> enhancePrompt() async {
    final text = promptController.text.trim();
    if (text.length < 2) {
      showToast(context, 'Write a few words, then tap Enhance');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => enhancing = true);
    try {
      final better = await AppScope.read(context).enhancePrompt(text, type: studioType, photo: photo != null);
      if (mounted) promptController.text = better;
    } on ApiError catch (e) {
      if (mounted) showToast(context, e.message);
    } finally {
      if (mounted) setState(() => enhancing = false);
    }
  }
}
