import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/photos.dart';

/// Antes e depois: uma foto sobre a outra, com a divisória arrastável.
/// Sem abas nem miniaturas; "ANTES" e "DEPOIS" ficam sobre a própria foto.
class BeforeAfterSlider extends StatefulWidget {
  const BeforeAfterSlider({super.key, required this.before, required this.after, this.rounded = true});
  final PatientPhoto before;
  final PatientPhoto after;
  final bool rounded;

  @override
  State<BeforeAfterSlider> createState() => _BeforeAfterSliderState();
}

class _BeforeAfterSliderState extends State<BeforeAfterSlider> {
  double _pos = 0.5;

  Widget _img(PatientPhoto p) => p.url == null
      ? const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white38, size: 40))
      : Image.network(p.url!, fit: BoxFit.cover, gaplessPlayback: true,
          loadingBuilder: (c, child, prog) => prog == null ? child : const Center(child: CircularProgressIndicator(color: Colors.white54)),
          errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white38, size: 40)));

  Widget _tag(String label, DateTime d, {required bool right}) => Positioned(
        top: 12,
        left: right ? null : 12,
        right: right ? 12 : null,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
              Text(formatDate(d), style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.rounded ? 12 : 0),
        child: LayoutBuilder(builder: (context, c) {
          void move(double dx) => setState(() => _pos = (dx / c.maxWidth).clamp(0.0, 1.0));
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) => move(d.localPosition.dx),
            onTapDown: (d) => move(d.localPosition.dx),
            child: Semantics(
              slider: true,
              label: 'Divisória entre antes e depois',
              value: '${(_pos * 100).round()}%',
              onIncrease: () => setState(() => _pos = (_pos + 0.05).clamp(0.0, 1.0)),
              onDecrease: () => setState(() => _pos = (_pos - 0.05).clamp(0.0, 1.0)),
              child: Stack(fit: StackFit.expand, children: [
                ColoredBox(color: const Color(0xFF111111), child: _img(widget.after)),
                ClipRect(clipper: _LeftClipper(_pos), child: ColoredBox(color: const Color(0xFF111111), child: _img(widget.before))),
                Positioned(left: c.maxWidth * _pos - 1.5, top: 0, bottom: 0, child: Container(width: 3, color: Colors.white)),
                Positioned(
                  left: c.maxWidth * _pos - 22,
                  top: c.maxHeight / 2 - 22,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black26)]),
                    child: const Icon(Icons.code, size: 22, color: Color(0xFF333333)),
                  ),
                ),
                _tag('ANTES', widget.before.takenAt, right: false),
                _tag('DEPOIS', widget.after.takenAt, right: true),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  _LeftClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClipper old) => old.fraction != fraction;
}

/// Tela cheia: só a foto e a divisória.
class BeforeAfterFullscreen extends StatelessWidget {
  const BeforeAfterFullscreen({super.key, required this.before, required this.after, this.canShare = false});
  final PatientPhoto before;
  final PatientPhoto after;
  final bool canShare;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      body: SafeArea(
        child: Stack(children: [
          Column(children: [
            Expanded(
              child: Center(
                child: LayoutBuilder(builder: (context, c) {
                  final side = c.maxWidth < c.maxHeight ? c.maxWidth : c.maxHeight;
                  return SizedBox(width: side, child: BeforeAfterSlider(before: before, after: after, rounded: false));
                }),
              ),
            ),
            if (!canShare)
              const Padding(
                padding: EdgeInsets.all(10),
                child: Text('Uso interno · a paciente não autorizou a divulgação',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
              ),
          ]),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filledTonal(
              tooltip: 'Fechar',
              style: IconButton.styleFrom(backgroundColor: Colors.white24, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Escolher quais fotos ficam como Antes e Depois.
Future<(PatientPhoto, PatientPhoto)?> pickBeforeAfter(
    BuildContext context, List<PatientPhoto> photos, PatientPhoto before, PatientPhoto after) {
  final sorted = [...photos]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  var b = before, a = after;
  return showDialog<(PatientPhoto, PatientPhoto)>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      Widget row(bool isBefore) => SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: sorted.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final p = sorted[i];
                final on = (isBefore ? b : a).id == p.id;
                return GestureDetector(
                  onTap: () => set(() {
                    if (isBefore) {
                      b = p;
                    } else {
                      a = p;
                    }
                  }),
                  child: Column(children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: on ? AppColors.primary : Colors.transparent, width: 2.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: p.url == null ? const Icon(Icons.photo_outlined) : Image.network(p.url!, fit: BoxFit.cover),
                    ),
                    const SizedBox(height: 3),
                    Text(formatDate(p.takenAt),
                        style: TextStyle(fontSize: 12, color: on ? AppColors.primary : AppColors.muted, fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
                  ]),
                );
              },
            ),
          );
      return AlertDialog(
        title: const Text('Trocar fotos'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Antes', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 6),
            row(true),
            const SizedBox(height: 12),
            const Text('Depois', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 6),
            row(false),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, (b, a)), child: const Text('Pronto')),
        ],
      );
    }),
  );
}
