import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Permite conferir o resultado antes de substituir a imagem do evento.
Future<XFile?> ajustarBannerEvento(BuildContext context, XFile arquivo) async {
  final bytes = await arquivo.readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  if (!context.mounted) {
    frame.image.dispose();
    return null;
  }
  try {
    return await showDialog<XFile>(
      context: context,
      builder: (_) => _AjusteBanner(bytes: bytes, imagem: frame.image),
    );
  } finally {
    frame.image.dispose();
  }
}

class _AjusteBanner extends StatefulWidget {
  const _AjusteBanner({required this.bytes, required this.imagem});
  final Uint8List bytes;
  final ui.Image imagem;

  @override
  State<_AjusteBanner> createState() => _AjusteBannerState();
}

class _AjusteBannerState extends State<_AjusteBanner> {
  bool _imagemInteira = true;
  double _posicaoX = 0;
  double _posicaoY = 0;
  bool _gerando = false;
  bool get _usarFundoSombreado =>
      _imagemInteira && widget.imagem.height > widget.imagem.width;

  Future<void> _confirmar() async {
    setState(() => _gerando = true);
    try {
      const destino = Size(1600, 900);
      final tamanho = Size(
        widget.imagem.width.toDouble(),
        widget.imagem.height.toDouble(),
      );
      final fit = _imagemInteira ? BoxFit.contain : BoxFit.cover;
      final ajuste = applyBoxFit(fit, tamanho, destino);
      final alinhamento = Alignment(_posicaoX, _posicaoY);
      final origem = alinhamento.inscribe(ajuste.source, Offset.zero & tamanho);
      final area = alinhamento.inscribe(
        ajuste.destination,
        Offset.zero & destino,
      );
      final gravador = ui.PictureRecorder();
      final canvas = Canvas(gravador);
      canvas.drawRect(
        Offset.zero & destino,
        Paint()..color = const Color(0xFF181818),
      );
      if (_usarFundoSombreado) {
        final fundo = applyBoxFit(BoxFit.cover, tamanho, destino);
        canvas.drawImageRect(
          widget.imagem,
          Alignment.center.inscribe(fundo.source, Offset.zero & tamanho),
          Offset.zero & destino,
          Paint()..filterQuality = FilterQuality.high,
        );
        canvas.drawRect(
          Offset.zero & destino,
          Paint()..color = Colors.black.withValues(alpha: 0.75),
        );
      }
      canvas.drawImageRect(
        widget.imagem,
        origem,
        area,
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = gravador.endRecording();
      final imagem = await picture.toImage(1600, 900);
      picture.dispose();
      final dados = await imagem.toByteData(format: ui.ImageByteFormat.png);
      imagem.dispose();
      if (dados == null) throw StateError('Não foi possível gerar a imagem.');
      final arquivo = XFile.fromData(
        dados.buffer.asUint8List(),
        name: 'banner-evento.png',
        mimeType: 'image/png',
      );
      if (mounted) Navigator.of(context).pop(arquivo);
    } catch (_) {
      if (mounted) {
        setState(() => _gerando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível preparar o banner. Tente outra imagem.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ajustar banner do evento'),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Prévia em 16:9. Para melhor resultado, use uma imagem horizontal de 1600 × 900 pixels.',
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRect(
                child: ColoredBox(
                  color: const Color(0xFF181818),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_usarFundoSombreado) ...[
                        Image.memory(widget.bytes, fit: BoxFit.cover),
                        ColoredBox(color: Colors.black.withValues(alpha: 0.75)),
                      ],
                      Image.memory(
                        widget.bytes,
                        fit: _imagemInteira ? BoxFit.contain : BoxFit.cover,
                        alignment: Alignment(_posicaoX, _posicaoY),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar imagem inteira'),
              subtitle: Text(
                _imagemInteira
                    ? 'Preserva toda a arte; imagens verticais têm fundo sombreado.'
                    : 'Preenche o quadro; partes da imagem podem ser cortadas.',
              ),
              value: _imagemInteira,
              onChanged: _gerando
                  ? null
                  : (v) => setState(() => _imagemInteira = v),
            ),
            if (!_imagemInteira) ...[
              const Text('Ajuste horizontal'),
              Slider(
                value: _posicaoX,
                min: -1,
                max: 1,
                onChanged: _gerando
                    ? null
                    : (v) => setState(() => _posicaoX = v),
              ),
              const Text('Ajuste vertical'),
              Slider(
                value: _posicaoY,
                min: -1,
                max: 1,
                onChanged: _gerando
                    ? null
                    : (v) => setState(() => _posicaoY = v),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _gerando ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _gerando ? null : _confirmar,
        child: Text(_gerando ? 'Preparando...' : 'Usar banner'),
      ),
    ],
  );
}
