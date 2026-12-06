import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../Theme/app_theme.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import 'student_photo_viewer_dialog.dart';

class ChildSwitcherBar extends StatefulWidget {
  const ChildSwitcherBar({super.key});

  @override
  State<ChildSwitcherBar> createState() => _ChildSwitcherBarState();
}

class _ChildSwitcherBarState extends State<ChildSwitcherBar> {
  final Map<String, GlobalKey> _itemKeys = {};
  final GlobalKey _scrollViewportKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  String? _lastScrolledActiveId;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String id) =>
      _itemKeys.putIfAbsent(id, () => GlobalKey());

  void _scrollToSelectedHorizontally(String activeId) {
    if (_lastScrolledActiveId == activeId) return;
    _lastScrolledActiveId = activeId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      if (position.maxScrollExtent <= 0) return;

      final itemRender =
          _itemKeys[activeId]?.currentContext?.findRenderObject();
      final viewportRender =
          _scrollViewportKey.currentContext?.findRenderObject();
      if (itemRender is! RenderBox || viewportRender is! RenderBox) return;
      if (!itemRender.attached || !viewportRender.attached) return;

      final itemTopLeft = itemRender.localToGlobal(
        Offset.zero,
        ancestor: viewportRender,
      );
      final itemCenter = itemTopLeft.dx + (itemRender.size.width / 2);
      final viewportCenter = viewportRender.size.width / 2;
      final target = (position.pixels + itemCenter - viewportCenter).clamp(
        0.0,
        position.maxScrollExtent,
      );

      if ((target - position.pixels).abs() > 1.0) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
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

    if (children.length > 1) {
      _scrollToSelectedHorizontally(activeId);
    }

    const barHeight = 48.0;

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
      child: SizedBox(
        height: barHeight,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useInwardSlots =
                  children.length <= 3 && constraints.maxWidth >= 285;
              final pillMinWidth = children.length == 2 ? 172.0 : 158.0;

              return SingleChildScrollView(
                key: _scrollViewportKey,
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    maxWidth: useInwardSlots
                        ? constraints.maxWidth
                        : double.infinity,
                  ),
                  child: Row(
                    mainAxisAlignment: useInwardSlots
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.spaceBetween,
                    children: [
                      for (int idx = 0; idx < children.length; idx++)
                        if (useInwardSlots && children[idx].id != activeId)
                          Expanded(
                            child: Center(
                              child: KeyedSubtree(
                                key: _keyFor(children[idx].id),
                                child: _buildChildPill(
                                  context,
                                  controller,
                                  children[idx],
                                  idx,
                                  false,
                                  pillMinWidth: pillMinWidth,
                                ),
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: EdgeInsets.only(
                              left: useInwardSlots || idx == 0 ? 0 : 4,
                              right: useInwardSlots || idx == children.length - 1
                                  ? 0
                                  : 4,
                            ),
                            child: KeyedSubtree(
                              key: _keyFor(children[idx].id),
                              child: _buildChildPill(
                                context,
                                controller,
                                children[idx],
                                idx,
                                children[idx].id == activeId,
                                pillMinWidth: pillMinWidth,
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildChildPill(
    BuildContext context,
    ParentController controller,
    ChildProfile child,
    int index,
    bool isSelected, {
    double pillMinWidth = 168,
  }) {
    final isOnBus = controller.isChildIdOnBus(child.id);
    final fallbackPreset = fallbackAvatarPresetFor(child, index);
    const avatarSize = 28.0;
    const pillHeight = 48.0;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${child.name}, Roll ${child.rollNumber}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!isSelected) {
            _lastScrolledActiveId = null;
            controller.switchChild(child.id);
          } else {
            _lastScrolledActiveId = null;
            _scrollToSelectedHorizontally(child.id);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: pillHeight,
          constraints: isSelected
              ? BoxConstraints(minWidth: pillMinWidth)
              : const BoxConstraints(),
          padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 16 : 12,
          ),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF2DD4BF) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: avatarSize,
                    height: avatarSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected
                            ? Colors.black.withValues(alpha: 0.18)
                            : AppTheme.border(context),
                        width: 1.5,
                      ),
                    ),
                    child: ClipOval(
                      child: buildSmartAvatarImage(
                        child.avatarUrl,
                        width: avatarSize,
                        height: avatarSize,
                        iconSize: 16,
                        fallbackPreset: fallbackPreset,
                      ),
                    ),
                  ),
                  if (!isSelected && isOnBus)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 13,
                        height: 13,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBBF24),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.card(context),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.directions_bus_rounded,
                          size: 8,
                          color: Colors.black,
                        ),
                      ),
                    ),
                ],
              ),
              if (isSelected) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 40),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: _buildLabelColumn(context, controller, child),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabelColumn(
    BuildContext context,
    ParentController controller,
    ChildProfile child,
  ) {
    final nameText = Text(
      child.name.split(' ').first,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Colors.black,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 92),
              child: nameText,
            ),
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
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            color: Colors.black.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}
