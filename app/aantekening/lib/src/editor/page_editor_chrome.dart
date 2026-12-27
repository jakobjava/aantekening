part of 'page_editor.dart';

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Panel(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            error,
            style: TextStyle(fontSize: Lettering.small, color: tones.text),
          ),
        ),
      ),
    );
  }
}
