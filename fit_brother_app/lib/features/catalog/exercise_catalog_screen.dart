import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import 'catalog_provider.dart';

class ExerciseCatalogScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const ExerciseCatalogScreen({super.key, this.embedded = false});

  @override
  ConsumerState<ExerciseCatalogScreen> createState() =>
      _ExerciseCatalogScreenState();
}

class _ExerciseCatalogScreenState extends ConsumerState<ExerciseCatalogScreen> {
  final _searchCtrl = TextEditingController();
  CatalogSearchQuery _query = const CatalogSearchQuery();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applySearch() {
    setState(() {
      _query = _query.copyWith(query: _searchCtrl.text.trim(), offset: 0);
    });
  }

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _query = const CatalogSearchQuery();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isTrainer =
        ref.watch(authProvider.select((s) => s.role)) == 'TRAINER';
    final filtersAsync = ref.watch(catalogFiltersProvider);
    final searchAsync = ref.watch(catalogSearchProvider(_query));
    final colors = context.fitColors;

    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSearchBar(),
              const SizedBox(height: 12),
              _buildScopeChips(),
              const SizedBox(height: 12),
              filtersAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (filters) => _buildDropdownFilters(filters),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: searchAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline,
                            color: colors.danger, size: 42),
                        const SizedBox(height: 8),
                        Text(
                          'Erro ao carregar biblioteca:\n$err',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.danger),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () =>
                              ref.invalidate(catalogSearchProvider(_query)),
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                    ),
                  ),
                  data: (res) {
                    if (res.items.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.fitness_center,
                                size: 56, color: colors.textSecondary),
                            const SizedBox(height: 12),
                            Text(
                              'Nenhum exercício encontrado com os filtros selecionados.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: _clearFilters,
                              child: const Text('Limpar filtros'),
                            ),
                          ],
                        ),
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(catalogSearchProvider(_query)),
                      child: ListView.separated(
                        itemCount: res.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _buildExerciseCard(context, res.items[index]),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Biblioteca de Exercícios'),
        actions: const [ThemeModeToggleButton()],
      ),
      floatingActionButton: isTrainer
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/catalog/create'),
              icon: const Icon(Icons.add),
              label: const Text('Novo Exercício'),
            )
          : null,
      body: body,
    );
  }

  Widget _buildSearchBar() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Buscar exercício em português...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        _applySearch();
                      },
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _applySearch(),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          onPressed: _applySearch,
          child: const Text('Buscar'),
        ),
      ],
    );
  }

  Widget _buildScopeChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text('Todos'),
          selected: _query.scope == 'all',
          onSelected: (_) =>
              setState(() => _query = _query.copyWith(scope: 'all', offset: 0)),
        ),
        ChoiceChip(
          label: const Text('Catálogo Global'),
          selected: _query.scope == 'global',
          onSelected: (_) => setState(
              () => _query = _query.copyWith(scope: 'global', offset: 0)),
        ),
        ChoiceChip(
          label: const Text('Meus Customizados'),
          selected: _query.scope == 'custom',
          onSelected: (_) => setState(
              () => _query = _query.copyWith(scope: 'custom', offset: 0)),
        ),
      ],
    );
  }

  Widget _buildDropdownFilters(CatalogFiltersData filters) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        SizedBox(
          width: 190,
          child: DropdownButtonFormField<String>(
            initialValue: _query.muscle,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Grupo Muscular',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              const DropdownMenuItem(
                  value: '', child: Text('Todos os músculos')),
              ...filters.muscleGroups.map(
                (m) => DropdownMenuItem(value: m.code, child: Text(m.namePT)),
              ),
            ],
            onChanged: (val) => setState(
              () => _query = _query.copyWith(muscle: val ?? '', offset: 0),
            ),
          ),
        ),
        SizedBox(
          width: 180,
          child: DropdownButtonFormField<String>(
            initialValue: _query.equipment,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Equipamento',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              const DropdownMenuItem(
                  value: '', child: Text('Todos equipamentos')),
              ...filters.equipments.map(
                (eq) =>
                    DropdownMenuItem(value: eq.code, child: Text(eq.namePT)),
              ),
            ],
            onChanged: (val) => setState(
              () => _query = _query.copyWith(equipment: val ?? '', offset: 0),
            ),
          ),
        ),
        SizedBox(
          width: 180,
          child: DropdownButtonFormField<String>(
            initialValue: _query.category,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Categoria',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              const DropdownMenuItem(
                  value: '', child: Text('Todas categorias')),
              ...filters.categories.map(
                (c) => DropdownMenuItem(value: c.code, child: Text(c.namePT)),
              ),
            ],
            onChanged: (val) => setState(
              () => _query = _query.copyWith(category: val ?? '', offset: 0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExerciseCard(BuildContext context, CatalogExerciseSummary ex) {
    final colors = context.fitColors;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/catalog/${ex.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ex.namePT,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: colors.textSecondary),
                ],
              ),
              if (ex.nameEN.isNotEmpty && ex.nameEN != ex.namePT)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    ex.nameEN,
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _tagChip(ex.primaryMusclePT, colors.info),
                  _tagChip(ex.equipmentPT, colors.success),
                  _tagChip(ex.categoryPT, colors.warning),
                  _tagChip(
                    ex.isCustom ? 'Customizado' : 'Catálogo Público',
                    ex.isCustom ? colors.accentText : colors.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tagChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
