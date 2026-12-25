import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../alerts/touch.dart';
import '../i18n/i18n.dart';
import '../phone_question.dart';
import '../theme.dart';
import '../widgets/design.dart';
import '../widgets/toast.dart';

/// One photo, taken in the app and handed back as JPEG bytes: the decline
/// report's "Add a photo" (Figma RES-15). The back camera and a shutter, then
/// the still with Use photo and Retake.
///
/// The file the camera writes is deleted as soon as it is read; only the
/// bytes leave this screen. Pops with them, or with null when closed first.
class QuickPhotoScreen extends StatefulWidget {
  const QuickPhotoScreen({super.key, required this.title});

  /// What the photo is for: "What you found".
  final String title;

  @override
  State<QuickPhotoScreen> createState() => _QuickPhotoScreenState();
}

class _QuickPhotoScreenState extends State<QuickPhotoScreen>
    with WidgetsBindingObserver {
  CameraDescription? _camera;
  CameraController? _controller;
  Uint8List? _still;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final c = _controller;
    _controller = null;
    if (c != null) unawaited(c.dispose());
    super.dispose();
  }

  /// Let go of the camera while the app is away, and take it back after,
  /// unless the photo is already taken.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final c = _controller;
      _controller = null;
      if (c != null) unawaited(c.dispose());
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed &&
        _controller == null &&
        _camera != null &&
        _still == null) {
      unawaited(_open());
    }
  }

  Future<void> _start() async {
    try {
      // Android shows one question at a time ([PhoneQuestion]).
      await PhoneQuestion.clear();
      if (!mounted) return;
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _fail(t('No camera found on this phone.'));
        return;
      }
      _camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      await _open();
    } on CameraException catch (e) {
      _fail(e.description ?? t('Camera permission denied.'));
    } catch (_) {
      _fail(t('Could not start the camera.'));
    }
  }

  Future<void> _open() async {
    final camera = _camera;
    if (camera == null) return;
    final controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _controller = controller;
    try {
      await controller.initialize();
      // Let go of while it opened (the screen closed, the app away).
      if (!identical(_controller, controller)) {
        await controller.dispose();
        return;
      }
      if (mounted) setState(() => _error = null);
    } on CameraException catch (e) {
      if (identical(_controller, controller)) _controller = null;
      await controller.dispose();
      _fail(e.description ?? t('Could not start the camera.'));
    }
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _shoot() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _busy) return;
    Touch.firm();
    setState(() => _busy = true);
    try {
      final shot = await c.takePicture();
      final bytes = await shot.readAsBytes();
      unawaited(_discard(shot.path));
      // The still shows in its place; the camera is not needed until Retake.
      _controller = null;
      await c.dispose();
      if (mounted) {
        setState(() {
          _still = bytes;
          _busy = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(
        context,
      ).toast(t('Could not capture the photo. Try again.'), ToastTone.error);
    }
  }

  static Future<void> _discard(String path) async {
    try {
      await File(path).delete();
    } catch (_) {
      // Never written, or already gone: nothing is kept either way.
    }
  }

  Future<void> _retake() async {
    setState(() => _still = null);
    await _open();
  }

  @override
  Widget build(BuildContext context) =>
      DarkGround(child: Builder(builder: _screen));

  Widget _screen(BuildContext context) {
    final still = _still;
    final error = _error;
    final c = _controller;
    final Widget view;
    if (still != null) {
      view = Image.memory(still, fit: BoxFit.contain);
    } else if (error != null) {
      view = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            error,
            textAlign: TextAlign.center,
            style: context.type.body.copyWith(color: Colors.white),
          ),
        ),
      );
    } else if (c != null && c.value.isInitialized) {
      view = Center(child: CameraPreview(c));
    } else {
      view = Center(child: Spinner(size: 32, label: t('Starting the camera')));
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Row(
                children: [
                  BackWell(onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.subtitle.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: view,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: still != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppButton(
                          t('Use photo'),
                          run: true,
                          onPressed: () => Navigator.of(context).pop(still),
                        ),
                        const SizedBox(height: 10),
                        AppButton.secondary(t('Retake'), onPressed: _retake),
                      ],
                    )
                  : error != null
                  ? AppButton.secondary(
                      t('Close'),
                      onPressed: () => Navigator.of(context).maybePop(),
                    )
                  : Center(
                      child: _Shutter(busy: _busy, onTap: _shoot),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The white shutter: a 76px ring around the button, dimmed while a photo is
/// being taken.
class _Shutter extends StatelessWidget {
  const _Shutter({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: t('Take the photo'),
    enabled: !busy,
    excludeSemantics: true,
    onTap: busy ? null : onTap,
    child: GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        width: 76,
        height: 76,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: busy ? Colors.white38 : Colors.white,
          ),
        ),
      ),
    ),
  );
}
