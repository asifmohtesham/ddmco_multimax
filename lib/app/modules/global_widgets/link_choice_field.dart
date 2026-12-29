// Keep the app's shared Material APIs until its Material migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:multimax/app/modules/global_widgets/link_field_widget.dart';
import 'package:multimax/app/modules/global_widgets/link_search_sheet.dart';

/// A Link field over choices the screen has already loaded: the standard
/// [LinkFieldWidget], opening [LinkSearchSheet] to search [choices].
///
/// To search the server instead, use `showLinkSearchSheet`.
class LinkChoiceField extends StatelessWidget {
  final String? value;
  final String labelText;
  final String hintText;
  final IconData prefixIcon;

  /// Read at every search, so choices that arrive late are still found.
  final Iterable<String> Function() choices;

  /// Null makes the field read-only.
  final ValueChanged<String>? onSelected;

  /// Null offers no clear button.
  final VoidCallback? onClear;

  const LinkChoiceField({
    super.key,
    required this.value,
    required this.labelText,
    required this.hintText,
    required this.prefixIcon,
    required this.choices,
    required this.onSelected,
    this.onClear,
  });

  void _pick() {
    Get.bottomSheet<void>(
      LinkSearchSheet(
        title: hintText,
        onSearch: (query) async {
          final text = query.trim().toLowerCase();
          return [
            for (final choice in choices())
              if (choice.toLowerCase().contains(text)) choice,
          ];
        },
        onSelected: (choice) => onSelected?.call(choice),
      ),
      isScrollControlled: true,
    );
  }

  @override
  Widget build(BuildContext context) => _ValueText(
    // A new value gets a new text controller. Writing to the old one during a
    // build would notify an enclosing Form, which Flutter forbids.
    key: ValueKey(value),
    text: value ?? '',
    builder: (controller) => LinkFieldWidget(
      controller: controller,
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      isReadOnly: onSelected == null,
      onTap: _pick,
      onClear: onClear,
    ),
  );
}

/// Owns the text controller [LinkFieldWidget] shows [text] with.
class _ValueText extends StatefulWidget {
  final String text;
  final Widget Function(TextEditingController controller) builder;

  const _ValueText({super.key, required this.text, required this.builder});

  @override
  State<_ValueText> createState() => _ValueTextState();
}

class _ValueTextState extends State<_ValueText> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
}
