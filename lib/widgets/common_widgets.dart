import 'package:material_ui/material_ui.dart';

import '../models/app_models.dart';
import '../services/data_service.dart';
import '../utils/registration_rules.dart';
import '../utils/app_images.dart';
import 'slot_image.dart';

/// FutureBuilder içinde tekrar eden "yükleniyor / hata" durumlarını yönetir.
/// Veri hazırsa null döner ve ekran kendi içeriğini çizer.
Widget? buildAsyncState<T>(AsyncSnapshot<T> snapshot) {
  if (snapshot.hasError) {
    return ErrorView(message: '${snapshot.error}');
  }
  if (!snapshot.hasData) {
    return const Center(child: CircularProgressIndicator());
  }
  return null;
}

/// Servisten gelen hatayı kullanıcıya gösterilecek sade metne çevirir
/// ("Bad state: ..." gibi teknik önekler gösterilmez).
String describeError(Object e) => switch (e) {
      StateError(:final message) => message,
      AccessDenied(:final message) => 'Yetkiniz yok: $message',
      ArgumentError(:final message) => '$message',
      _ => '$e',
    };

/// Bir işlemi çalıştırır; hata olursa SnackBar ile gösterir.
/// Başarılıysa true döner.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (context.mounted && success != null) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, describeError(e), error: true);
    return false;
  }
}

/// Seçenek grubu: sığdığında SegmentedButton, dar ekranda alt alta
/// sarılan seçim çipleri (telefonda yazıların kesilmemesi için).
class ChoiceSegments<T> extends StatelessWidget {
  const ChoiceSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, IconData, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= options.length * 135) {
          return SegmentedButton<T>(
            segments: [
              for (final (value, icon, label) in options)
                ButtonSegment(value: value, icon: Icon(icon), label: Text(label)),
            ],
            selected: {selected},
            onSelectionChanged: (v) => onChanged(v.first),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, icon, label) in options)
              ChoiceChip(
                avatar: Icon(icon, size: 18),
                label: Text(label),
                selected: value == selected,
                showCheckmark: false,
                onSelected: (_) => onChanged(value),
              ),
          ],
        );
      },
    );
  }
}

/// Sayfa üstü bilgi / uyarı bandı.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.icon,
    required this.text,
    this.color,
    this.action,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: c, width: 4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}

/// Kısa bilgi mesajı (SnackBar).
void showMessage(BuildContext context, String text, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? scheme.error : null,
      behavior: SnackBarBehavior.floating,
    ));
}

/// Evet/Hayır onayı.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String okText = 'Onayla',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(okText),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Harf notuna göre renk (grafik ve rozetlerde ortak kullanılır).
Color gradeColor(String? letter) {
  return switch (letter) {
    'AA' => const Color(0xFF1B8A3A),
    'BA' => const Color(0xFF2E9E5B),
    'BB' => const Color(0xFF00897B),
    'CB' => const Color(0xFF0277BD),
    'CC' => const Color(0xFF5E6AD2),
    'DC' => const Color(0xFFE0A000),
    'DD' => const Color(0xFFEF6C00),
    'FF' => const Color(0xFFC62828),
    'GR' => const Color(0xFFAD1457),
    'DZ' => const Color(0xFF8E244D),
    _ => Colors.grey,
  };
}

/// Ders seçim ekranındaki kategori renkleri.
Color categoryColor(CourseCategory c) => switch (c) {
      CourseCategory.alttan => const Color(0xFFD32F2F),
      CourseCategory.donem => const Color(0xFF1565C0),
      CourseCategory.ustten => const Color(0xFF7B1FA2),
      CourseCategory.gecildi => Colors.grey,
    };

IconData categoryIcon(CourseCategory c) => switch (c) {
      CourseCategory.alttan => Icons.replay,
      CourseCategory.donem => Icons.school_outlined,
      CourseCategory.ustten => Icons.trending_up,
      CourseCategory.gecildi => Icons.check_circle_outline,
    };

/// Uygulama logosu: beyaz yuvarlak köşeli kare içinde üniversite binası.
/// (Uygulama simgesi de aynı tasarımla üretildi: web/icons, android/res.)
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Icon(Icons.account_balance, size: size * 0.56, color: const Color(0xFF003B5C)),
    );
  }
}

/// Liste boş olduğunda gösterilen bilgi.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Görsel eklenmişse küçük çizim, yoksa simge.
            SlotImage(
              ImageSlot.bosListe,
              fit: BoxFit.contain,
              fallback: Icon(icon, size: 56, color: scheme.outline),
              builder: (_, image) => SizedBox(width: 132, height: 132, child: image),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Bir hata oluştu:\n$message',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }
}

/// Renkli harf notu rozeti (AA yeşil ... FF kırmızı).
class LetterGradeChip extends StatelessWidget {
  const LetterGradeChip({super.key, required this.letter, this.size = 44});

  final String? letter;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = gradeColor(letter);
    return Container(
      width: size,
      padding: const EdgeInsets.symmetric(vertical: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.8)),
      ),
      child: Text(
        letter ?? '—',
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// Küçük renkli etiket (durum, kategori...).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, required this.color, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    // Koyu temada koyu renkli yazılar okunmaz: rengi açarak kontrast sağlanır.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Color.lerp(color, Colors.white, 0.45)! : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.22 : 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// İstatistik kartlarını ekran genişliğine göre eşit sütunlara dizer
/// (telefonda 2, geniş ekranda 4-6 sütun).
class StatGrid extends StatelessWidget {
  const StatGrid({
    super.key,
    required this.children,
    this.minWidth = 160,
    this.minColumns = 2,
  });

  final List<Widget> children;
  final double minWidth;
  final int minColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final cols = ((constraints.maxWidth + gap) / (minWidth + gap))
            .floor()
            .clamp(minColumns, 6);
        final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      },
    );
  }
}

/// İstatistik ekranlarındaki küçük bilgi kartı.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
    this.width = 168,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: c.withValues(alpha: 0.14),
                child: Icon(icon, color: c, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bölüm başlığı (+ isteğe bağlı sağda eylem).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.icon});

  final String title;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Sayfa içeriğini geniş ekranda ortalayıp makul genişlikte tutar.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1100});

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

/// Akademisyen ekranlarında ders seçimi için açılır liste.
class CourseSelector extends StatelessWidget {
  const CourseSelector({
    super.key,
    required this.courses,
    required this.selected,
    required this.onChanged,
  });

  final List<Course> courses;
  final Course selected;
  final ValueChanged<Course> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Ders',
        prefixIcon: Icon(Icons.menu_book),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected.id,
          isExpanded: true,
          isDense: true,
          items: courses
              .map(
                (c) => DropdownMenuItem<String>(
                  value: c.id,
                  child: Text(
                    '${c.code} - ${c.name}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (id) {
            if (id == null) return;
            onChanged(courses.firstWhere((c) => c.id == id));
          },
        ),
      ),
    );
  }
}

/// Genel amaçlı açılır liste (DropdownButtonFormField yerine; value
/// parametresi yeni sürümlerde kullanımdan kalktığı için).
class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon == null ? null : Icon(icon),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// Bilgi satırı: simge + etiket + değer.
class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.text, {super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
