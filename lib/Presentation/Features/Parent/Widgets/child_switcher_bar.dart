import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../Theme/app_theme.dart';
import '../../../Widgets/app_snack_bar.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';

class ChildSwitcherBar extends StatefulWidget {
  const ChildSwitcherBar({super.key});

  @override
  State<ChildSwitcherBar> createState() => _ChildSwitcherBarState();
}

class _ChildSwitcherBarState extends State<ChildSwitcherBar> {
  final Map<String, GlobalKey> _itemKeys = {};
  String? _lastScrolledActiveId;

  GlobalKey _keyFor(String id) =>
      _itemKeys.putIfAbsent(id, () => GlobalKey());

  void _ensureSelectedVisible(String activeId) {
    if (_lastScrolledActiveId == activeId) return;
    _lastScrolledActiveId = activeId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _itemKeys[activeId]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0.5,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ParentController>();
    final children = controller.children;
    final activeId = controller.activeChildId;

    if (children.length <= 1) return const SizedBox.shrink();

    if (children.length > 2) {
      _ensureSelectedVisible(activeId);
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppTheme.border(context),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: children.length <= 2
          ? Row(
              children: children
                  .map((child) => Expanded(
                        child: _buildChildPill(
                          context,
                          controller,
                          child,
                          child.id == activeId,
                        ),
                      ))
                  .toList(),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: children
                      .map((child) => KeyedSubtree(
                            key: _keyFor(child.id),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 132),
                              child: _buildChildPill(
                                context,
                                controller,
                                child,
                                child.id == activeId,
                                compact: true,
                              ),
                            ),
                          ))
                      .toList(),
                ),
              ),
            ),
    );
  }

  Widget _buildChildPill(
    BuildContext context,
    ParentController controller,
    ChildProfile child,
    bool isSelected, {
    bool compact = false,
  }) {
    return GestureDetector(
      onTap: () {
        if (!isSelected) {
          _lastScrolledActiveId = null;
          controller.switchChild(child.id);
        } else {
          _lastScrolledActiveId = null;
          _ensureSelectedVisible(child.id);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2DD4BF) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: isSelected
                  ? Colors.black.withValues(alpha: 0.12)
                  : AppTheme.surface(context),
              child: Text(
                child.name.isNotEmpty ? child.name[0] : 'S',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.black : AppTheme.text(context),
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (compact)
              _buildLabelColumn(context, controller, child, isSelected, compact: true)
            else
              Flexible(
                child: _buildLabelColumn(
                  context,
                  controller,
                  child,
                  isSelected,
                  compact: false,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelColumn(
    BuildContext context,
    ParentController controller,
    ChildProfile child,
    bool isSelected, {
    required bool compact,
  }) {
    final nameText = Text(
      child.name.split(' ').first,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        color: isSelected ? Colors.black : AppTheme.text(context),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (compact)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 92),
                child: nameText,
              )
            else
              Flexible(child: nameText),
            if (controller.isChildIdOnBus(child.id)) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.directions_bus_rounded,
                size: 13,
                color: Color(0xFFFBBF24),
              ),
            ],
          ],
        ),
        Text(
          child.rollNumber,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            color: isSelected
                ? Colors.black.withValues(alpha: 0.6)
                : AppTheme.textSecondary(context),
          ),
        ),
      ],
    );
  }
}
