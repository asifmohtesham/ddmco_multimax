/// One print format the server can render to PDF for a DocType.
class PrintFormatOption {
  const PrintFormatOption(this.name, {this.isDefault = false});

  /// The Print Format name sent as `format` to `download_pdf`.
  /// "Standard" is Frappe's built-in layout of the DocType.
  final String name;

  /// Whether this is the DocType's `default_print_format`.
  final bool isDefault;

  @override
  bool operator ==(Object other) =>
      other is PrintFormatOption &&
      other.name == name &&
      other.isDefault == isDefault;

  @override
  int get hashCode => Object.hash(name, isDefault);

  @override
  String toString() =>
      'PrintFormatOption($name${isDefault ? ', default' : ''})';
}

/// The print formats offered for a DocType, in the order Desk shows them:
/// the default first, then the rest by name, with "Standard" always present.
class PrintFormatList {
  const PrintFormatList(this.options, {this.partial = false});

  /// Only "Standard": the server's list could not be read.
  static const standardOnly = PrintFormatList(
    [PrintFormatOption(standard)],
    partial: true,
  );

  static const standard = 'Standard';

  final List<PrintFormatOption> options;

  /// True when the server's own formats could not be loaded, so only
  /// "Standard" is offered.
  final bool partial;

  List<String> get names => [for (final o in options) o.name];

  /// The DocType default, or `null` when none is set.
  String? get defaultName {
    for (final o in options) {
      if (o.isDefault) return o.name;
    }
    return null;
  }

  /// The format to preselect: [remembered] when it is still offered, else
  /// the default, else the first entry.
  String initialSelection(String? remembered) {
    if (remembered != null && names.contains(remembered)) return remembered;
    return defaultName ?? options.first.name;
  }
}
