import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';

const adminLevels = ['N5', 'N4', 'N3', 'N2', 'N1'];
const adminKinds = {'vocab': 'Từ vựng', 'kanji': 'Kanji', 'grammar': 'Ngữ pháp'};

/// Loads once and shows progress, a retry button, or the result.
class AdminLoader<T> extends StatefulWidget {
  const AdminLoader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<AdminLoader<T>> createState() => _AdminLoaderState<T>();
}

class _AdminLoaderState<T> extends State<AdminLoader<T>> {
  late Future<T> _data = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Không tải được dữ liệu',
                    style: TextStyle(
                      color: AdminPalette.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${snapshot.error}'.replaceFirst('Exception: ', ''),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AdminPalette.textMuted),
                  ),
                  const SizedBox(height: 16),
                  AdminPrimaryButton(
                    label: 'Thử lại',
                    icon: Icons.refresh_rounded,
                    onPressed: () => setState(() {
                      _data = widget.load();
                    }),
                  ),
                ],
              ),
            );
          }
          return widget.builder(context, snapshot.data as T);
        },
      );
}

class AdminSearchField extends StatelessWidget {
  const AdminSearchField(
      {super.key,
      required this.hint,
      required this.onChanged,
      this.initialValue = ''});

  final String hint;
  final ValueChanged<String> onChanged;
  final String initialValue;

  @override
  Widget build(BuildContext context) => TextFormField(
        initialValue: initialValue,
        onChanged: onChanged,
        style: const TextStyle(color: AdminPalette.textPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AdminPalette.textMuted),
          prefixIcon:
              const Icon(Icons.search_rounded, color: AdminPalette.textMuted),
          filled: true,
          fillColor: AdminPalette.surfaceMuted,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      );
}

/// Picks one value, or all of them with null.
class AdminFilterChips extends StatelessWidget {
  const AdminFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final Map<String?, String> options;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in options.entries)
            ChoiceChip(
              label: Text(option.value),
              selected: option.key == selected,
              showCheckmark: false,
              backgroundColor: AdminPalette.surfaceMuted,
              selectedColor: AdminPalette.sidebarSelectedForeground,
              side: BorderSide.none,
              labelStyle: TextStyle(
                color: option.key == selected
                    ? AdminPalette.sidebar
                    : AdminPalette.textPrimary,
                fontWeight: FontWeight.w700,
              ),
              onSelected: (_) => onSelected(option.key),
            ),
        ],
      );
}

class AdminTag extends StatelessWidget {
  const AdminTag(this.label,
      {super.key, required this.color, required this.background});

  AdminTag.state(String state, {super.key})
      : label = switch (state) {
          'open' => 'Đang mở',
          'draft' => 'Bản nháp',
          _ => 'Đã lưu trữ',
        },
        color = state == 'open'
            ? AdminPalette.topicAccent
            : AdminPalette.neutralAccent,
        background = state == 'open'
            ? AdminPalette.topicSurface
            : AdminPalette.neutralSurface;

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      );
}

/// A word, kanji or grammar pattern with its meaning.
class AdminItemTile extends StatelessWidget {
  const AdminItemTile(this.item, {super.key, this.showUnit = false});

  final Map<String, dynamic> item;
  final bool showUnit;

  @override
  Widget build(BuildContext context) {
    final vietnamese = '${item['meaning_vi'] ?? ''}';
    final english = '${item['meaning_en'] ?? ''}';
    final reading = '${item['reading'] ?? ''}';
    final example = '${item['example'] ?? ''}';
    return AdminSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${item['text']}',
                style: const TextStyle(
                  color: AdminPalette.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (reading.isNotEmpty)
                Text(reading,
                    style: const TextStyle(color: AdminPalette.textMuted)),
              if (showUnit)
                AdminTag('${item['level']} · ${adminKinds[item['kind']]}',
                    color: AdminPalette.vocabularyAccent,
                    background: AdminPalette.vocabularySurface),
              if (vietnamese.isEmpty)
                const AdminTag('Chưa có tiếng Việt',
                    color: AdminPalette.roleplayAccent,
                    background: AdminPalette.roleplaySurface),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            vietnamese.isEmpty ? english : vietnamese,
            style: const TextStyle(color: AdminPalette.textPrimary),
          ),
          if (example.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Ví dụ: $example',
                style: const TextStyle(color: AdminPalette.textMuted)),
          ],
          if (showUnit) ...[
            const SizedBox(height: 4),
            Text('Chặng ${item['unit_id']}',
                style: const TextStyle(
                    color: AdminPalette.textMuted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}
