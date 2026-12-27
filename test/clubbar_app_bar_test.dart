import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clubbar_partner/core/theme/app_theme.dart';
import 'package:clubbar_partner/core/widgets/clubbar_app_bar.dart';

void main() {
  testWidgets('mostra título e aciona atualização sem exibir a marca', (
    tester,
  ) async {
    var atualizacoes = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          appBar: ClubbarAppBar(
            mostrarVoltar: true,
            titulo: 'Ingressos vendidos',
            actions: [
              IconButton(
                tooltip: 'Atualizar',
                onPressed: () => atualizacoes++,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
      ),
    );
    final materialDaBarra = find
        .descendant(of: find.byType(AppBar), matching: find.byType(Material))
        .first;
    expect(
      tester.widget<Material>(materialDaBarra).color,
      Colors.blue.shade800,
    );
    expect(find.text('Ingressos vendidos'), findsOneWidget);
    expect(find.text('Clubbar Partner'), findsNothing);
    await tester.tap(find.byTooltip('Atualizar'));
    expect(atualizacoes, 1);
  });
}
