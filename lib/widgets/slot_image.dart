import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/data_service_factory.dart';
import '../utils/app_images.dart';

/// [ImageSlot] yerine konan görsel. Görsel yoksa (ya da indirilemezse)
/// [fallback] gösterilir; varsayılan olarak hiçbir şey: ekran görselsiz de
/// eskisi gibi çalışır.
class SlotImage extends StatefulWidget {
  const SlotImage(
    this.slot, {
    super.key,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.fallback = const SizedBox.shrink(),
    this.builder,
  });

  final ImageSlot slot;
  final BoxFit fit;
  final Alignment alignment;
  final Widget fallback;

  /// Görsel varsa onu saran düzen (ör. yuvarlatılmış bir afiş).
  final Widget Function(BuildContext context, Widget image)? builder;

  @override
  State<SlotImage> createState() => _SlotImageState();
}

class _SlotImageState extends State<SlotImage> {
  Future<ImageProvider?>? _future;
  Uri? _server;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Uri? server;
    try {
      server = context.watch<DataSourceController>().serverUri;
    } on ProviderNotFoundException {
      server = null; // Önizleme / test: yalnızca uygulamanın içindeki dosyalar.
    }
    if (_future == null || server != _server) {
      _server = server;
      _failed = false;
      _future = _load(server);
    }
  }

  Future<ImageProvider?> _load(Uri? server) async {
    final src = await AppImages.instance.resolve(widget.slot, server: server);
    if (src == null) return null;
    if (src.asset != null) return AssetImage(src.asset!);
    // Web: tarayıcı kendi önbelleğini kullanır; başka sitedeki (bulut)
    // görseller CORS izni olmasa da <img> ile gösterilebilir.
    if (kIsWeb) {
      return NetworkImage(
        src.url!,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      );
    }
    final data = await AppImages.instance.bytes(src.url!);
    return data == null ? null : MemoryImage(data);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider?>(
      future: _future,
      builder: (context, snap) {
        final provider = snap.data;
        if (provider == null || _failed) return widget.fallback;
        final image = Image(
          image: provider,
          fit: widget.fit,
          alignment: widget.alignment,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) {
            // Bozuk dosya: bir sonraki çizimde yedeğe geç.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_failed) setState(() => _failed = true);
            });
            return widget.fallback;
          },
        );
        return widget.builder?.call(context, image) ?? image;
      },
    );
  }
}

/// Sayfa başına konan yuvarlatılmış afiş (görsel yoksa hiç yer kaplamaz).
class SlotBanner extends StatelessWidget {
  const SlotBanner(this.slot, {super.key, this.height = 140, this.margin});

  final ImageSlot slot;
  final double height;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return SlotImage(
      slot,
      builder: (context, image) => Padding(
        padding: margin ?? const EdgeInsets.only(bottom: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(height: height, width: double.infinity, child: image),
        ),
      ),
    );
  }
}
