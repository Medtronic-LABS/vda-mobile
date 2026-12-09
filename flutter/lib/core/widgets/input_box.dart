import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';

/// The PWA's input box: `rounded-xl bg-slate-900 border border-slate-800`, with the border turning emerald-500
/// on focus. Used by every form field (sign-in, sign-up, profile edit) and their dropdowns.
///
/// The app draws the box itself instead of using Flutter's outlined input, which in the browser came out 6 to 10 px
/// shorter than the PWA's boxes, with the text sitting high.
///
/// - [height] is the PWA's full height: vertical padding + one line of text + the two 1 px borders
///   (for example `py-2.5` + `text-sm` = 10 + 20 + 10 + 2 = 42).
/// - [padding] is the PWA's side padding (`px-3` = 12, `px-3.5` = 14); the 1 px border is added automatically.
/// - For a text field, pass its [focusNode] and give it [inputBoxDecoration]: the field is centred in the box, and
///   a tap anywhere in the box moves the cursor into it, as clicking a browser input box does.
///   For a dropdown, leave [focusNode] out: the dropdown fills the box, so the whole box opens it.
class InputBox extends StatefulWidget {
  const InputBox({
    super.key,
    required this.height,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.focusNode,
  });

  final double height;
  final EdgeInsetsGeometry padding;
  final Widget child;
  final FocusNode? focusNode;

  @override
  State<InputBox> createState() => _InputBoxState();
}

class _InputBoxState extends State<InputBox> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final focusNode = widget.focusNode;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: focusNode?.requestFocus,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: widget.height,
          padding: widget.padding,
          decoration: BoxDecoration(
            color: VdaColors.slate900,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _focused ? VdaColors.emerald500 : VdaColors.slate800),
          ),
          // A text field is centred: in the browser it draws its text at the top of any extra height it is given.
          child: focusNode == null ? widget.child : Align(alignment: Alignment.centerLeft, child: widget.child),
        ),
      ),
    );
  }
}

/// The decoration for a text field inside an [InputBox]: no border or padding of its own, the PWA's slate-500
/// placeholder, and no length counter.
InputDecoration inputBoxDecoration({String? hint}) => InputDecoration(
  isCollapsed: true,
  border: InputBorder.none,
  hintText: hint,
  hintStyle: const TextStyle(color: VdaColors.slate500),
  counterText: '',
);
