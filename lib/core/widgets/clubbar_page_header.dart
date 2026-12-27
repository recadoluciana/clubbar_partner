import 'package:flutter/material.dart';

import '../theme/clubbar_colors.dart';

class ClubbarPageHeader extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final Widget? tituloWidget;
  final Widget? subtituloWidget;
  final Widget? trailing;
  final TextStyle? tituloStyle;
  final EdgeInsetsGeometry padding;
  final bool mostrarVoltar;
  final VoidCallback? onVoltar;

  const ClubbarPageHeader({
    super.key,
    required this.titulo,
    required this.subtitulo,
    this.tituloWidget,
    this.subtituloWidget,
    this.trailing,
    this.tituloStyle,
    this.padding = const EdgeInsets.fromLTRB(18, 10, 16, 12),
    this.mostrarVoltar = false,
    this.onVoltar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ClubbarColors.primariaMedia,
            ClubbarColors.primariaClaro,
            ClubbarColors.fundo,
          ],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(22),
        ),
        boxShadow: [
          BoxShadow(
            color: ClubbarColors.sombra,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final exibirVoltar = mostrarVoltar && Navigator.canPop(context);
          final textos = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              tituloWidget ??
                  Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        tituloStyle ??
                        const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: ClubbarColors.primariaEscuro,
                        ),
                  ),
              const SizedBox(height: 2),
              subtituloWidget ??
                  Text(
                    subtitulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: ClubbarColors.textoSecundario,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
            ],
          );
          final conteudoPrincipal = exibirVoltar
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      tooltip: 'Voltar',
                      onPressed: onVoltar ?? () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                    Expanded(child: textos),
                  ],
                )
              : textos;

          if (trailing != null && constraints.maxWidth < 340) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                conteudoPrincipal,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: trailing),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: conteudoPrincipal),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          );
        },
      ),
    );
  }
}
