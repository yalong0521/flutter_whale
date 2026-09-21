import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_whale/flutter_whale.dart';

class AppPopup extends StatefulWidget {
  final ButtonViewBuilder buttonViewBuilder;
  final PopupViewBuilder popupViewBuilder;
  final PopupAnimator popupAnimator;
  final PopupBgShape? popupBgShape;
  final PopupAlignment popupAlignment;
  final double? offset;
  final bool popupVisible;
  final bool outsideDismissible;
  final List<PortalLabel<dynamic>> portalCandidateLabels;

  /// 将越界弹层沿指定轴移回选中的 Portal 范围，可能覆盖触发控件。
  /// 默认沿双轴平移；需要保留原锚点关系时可传入 const AxisFlag()。
  final AxisFlag shiftToWithinBound;
  final ValueChanged<bool>? onPopupVisibleChanged;

  const AppPopup({
    required this.buttonViewBuilder,
    required this.popupViewBuilder,
    required this.popupAnimator,
    this.popupBgShape,
    this.popupAlignment = PopupAlignment.bottomCenter,
    this.offset,
    this.popupVisible = false,
    this.outsideDismissible = true,
    this.portalCandidateLabels = const [PortalLabel.main],
    this.shiftToWithinBound = const AxisFlag(x: true, y: true),
    this.onPopupVisibleChanged,
    super.key,
  });

  @override
  State<AppPopup> createState() => _AppPopupState();
}

class _AppPopupState extends State<AppPopup> {
  final GlobalKey _buttonKey = GlobalKey();
  final GlobalKey _popupKey = GlobalKey();
  final _PopupGeometry _popupGeometry = _PopupGeometry();
  late bool _visible = widget.popupVisible;
  late PopupAlignment _popupAlignment = widget.popupAlignment;
  bool _firstVisible = false;
  Size? _popupSize;
  Rect? _buttonRect;

  double get _offset => widget.offset ?? 2.r;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      // KeepAlive 中未绘制页面的全局坐标可能是 NaN，尺寸必须直接取布局结果。
      final renderObj = _popupKey.currentContext?.findRenderObject();
      if (renderObj is RenderBox && renderObj.hasSize) {
        _popupSize = renderObj.size;
      }
      // 获取到之后就隐藏
      if (mounted) setState(() => _firstVisible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible || !_firstVisible;
    final popupSize = _popupSize;
    if (visible && popupSize != null) {
      final buttonRect = _getWidgetRect(_buttonKey);
      if (buttonRect != null) {
        _buttonRect = buttonRect;
        _popupAlignment = _reverseIfNotEnough(popupSize, buttonRect);
      }
    }

    final buttonAlignment = _getButtonAlignment();
    final popupView = widget.popupViewBuilder(_dismissPopup);
    final animPopupView = TweenAnimationBuilder<double>(
      curve: Curves.fastOutSlowIn,
      duration: kThemeAnimationDuration,
      tween: Tween(begin: 0, end: _visible ? 1 : 0),
      builder: (context, progress, child) {
        return widget.popupAnimator
            .build(
              _popupSize ?? Size.zero,
              _popupAlignment,
              buttonAlignment,
              progress,
              child!,
            )
            .padding(_getOffset());
      },
      child: Builder(
        key: _popupKey,
        builder: (context) {
          final popupBgShape = widget.popupBgShape;
          final buttonRect = _buttonRect ?? Rect.zero;
          return popupBgShape != null
              ? _PopupGeometryScope(
                  geometry: _popupGeometry,
                  child: popupBgShape.build(
                    _popupAlignment,
                    buttonRect,
                    popupView,
                  ),
                )
              : popupView;
        },
      ),
    );
    final buttonView = Builder(
      key: _buttonKey,
      builder: (context) {
        return widget.buttonViewBuilder(_visible, () {
          setState(() => _visible = !_visible);
          widget.onPopupVisibleChanged?.call(_visible);
        });
      },
    );
    return PortalTarget(
      visible: visible,
      portalCandidateLabels: widget.portalCandidateLabels,
      anchor: _PopupAnchor(
        follower: buttonAlignment,
        target: _getPopupAlignment(),
        shiftToWithinBound: widget.shiftToWithinBound,
        geometry: _popupGeometry,
        backgroundOffset: _getOffset()
            .resolve(Directionality.of(context))
            .topLeft,
      ),
      closeDuration: kThemeAnimationDuration,
      portalFollower: widget.outsideDismissible
          ? TapRegion(
              groupId: this,
              onTapOutside: (event) {
                setState(() => _visible = false);
                widget.onPopupVisibleChanged?.call(_visible);
              },
              child: animPopupView,
            )
          : animPopupView,
      child: widget.outsideDismissible
          ? TapRegion(groupId: this, child: buttonView)
          : buttonView,
    );
  }

  void _dismissPopup() {
    setState(() => _visible = false);
    widget.onPopupVisibleChanged?.call(_visible);
  }

  Alignment _getButtonAlignment() {
    switch (_popupAlignment) {
      case PopupAlignment.bottomCenter:
        return Alignment.topCenter;
      case PopupAlignment.topCenter:
        return Alignment.bottomCenter;
      case PopupAlignment.leftCenter:
        return Alignment.centerRight;
      case PopupAlignment.rightCenter:
        return Alignment.centerLeft;
      case PopupAlignment.bottomStart:
      case PopupAlignment.rightTop:
        return Alignment.topLeft;
      case PopupAlignment.bottomEnd:
      case PopupAlignment.leftTop:
        return Alignment.topRight;
      case PopupAlignment.topStart:
      case PopupAlignment.rightBottom:
        return Alignment.bottomLeft;
      case PopupAlignment.topEnd:
      case PopupAlignment.leftBottom:
        return Alignment.bottomRight;
    }
  }

  Alignment _getPopupAlignment() {
    switch (_popupAlignment) {
      case PopupAlignment.bottomCenter:
        return Alignment.bottomCenter;
      case PopupAlignment.topCenter:
        return Alignment.topCenter;
      case PopupAlignment.leftCenter:
        return Alignment.centerLeft;
      case PopupAlignment.rightCenter:
        return Alignment.centerRight;
      case PopupAlignment.bottomStart:
      case PopupAlignment.leftBottom:
        return Alignment.bottomLeft;
      case PopupAlignment.bottomEnd:
      case PopupAlignment.rightBottom:
        return Alignment.bottomRight;
      case PopupAlignment.topStart:
      case PopupAlignment.leftTop:
        return Alignment.topLeft;
      case PopupAlignment.topEnd:
      case PopupAlignment.rightTop:
        return Alignment.topRight;
    }
  }

  /// 是否需要反转方向
  PopupAlignment _reverseIfNotEnough(Size popupSize, Rect buttonRect) {
    final bottomNeedReverse =
        ScreenUtil.screenHeight - buttonRect.bottom - _offset <
        popupSize.height;
    final topNeedReverse = buttonRect.top - _offset < popupSize.height;
    final startNeedReverse = buttonRect.left - _offset < popupSize.width;
    final endNeedReverse =
        ScreenUtil.screenWidth - buttonRect.right - _offset < popupSize.width;
    switch (widget.popupAlignment) {
      case PopupAlignment.bottomCenter:
        return bottomNeedReverse
            ? PopupAlignment.topCenter
            : PopupAlignment.bottomCenter;
      case PopupAlignment.bottomStart:
        if (ScreenUtil.screenWidth - buttonRect.left < popupSize.width) {
          return bottomNeedReverse
              ? PopupAlignment.topEnd
              : PopupAlignment.bottomEnd;
        } else {
          return bottomNeedReverse
              ? PopupAlignment.topStart
              : PopupAlignment.bottomStart;
        }
      case PopupAlignment.bottomEnd:
        if (buttonRect.right < popupSize.width) {
          return bottomNeedReverse
              ? PopupAlignment.topStart
              : PopupAlignment.bottomStart;
        } else {
          return bottomNeedReverse
              ? PopupAlignment.topEnd
              : PopupAlignment.bottomEnd;
        }
      case PopupAlignment.topCenter:
        return topNeedReverse
            ? PopupAlignment.bottomCenter
            : PopupAlignment.topCenter;
      case PopupAlignment.topStart:
        if (ScreenUtil.screenWidth - buttonRect.left < popupSize.width) {
          return topNeedReverse
              ? PopupAlignment.bottomEnd
              : PopupAlignment.topEnd;
        } else {
          return topNeedReverse
              ? PopupAlignment.bottomStart
              : PopupAlignment.topStart;
        }
      case PopupAlignment.topEnd:
        if (buttonRect.right < popupSize.width) {
          return topNeedReverse
              ? PopupAlignment.bottomStart
              : PopupAlignment.topStart;
        } else {
          return topNeedReverse
              ? PopupAlignment.bottomEnd
              : PopupAlignment.topEnd;
        }
      case PopupAlignment.leftCenter:
        return startNeedReverse
            ? PopupAlignment.rightCenter
            : PopupAlignment.leftCenter;
      case PopupAlignment.leftTop:
        if (ScreenUtil.screenHeight - buttonRect.top < popupSize.height) {
          return startNeedReverse
              ? PopupAlignment.rightBottom
              : PopupAlignment.leftBottom;
        } else {
          return startNeedReverse
              ? PopupAlignment.rightTop
              : PopupAlignment.leftTop;
        }
      case PopupAlignment.leftBottom:
        if (buttonRect.bottom < popupSize.height) {
          return startNeedReverse
              ? PopupAlignment.rightTop
              : PopupAlignment.leftTop;
        } else {
          return startNeedReverse
              ? PopupAlignment.rightBottom
              : PopupAlignment.leftBottom;
        }
      case PopupAlignment.rightCenter:
        return endNeedReverse
            ? PopupAlignment.leftCenter
            : PopupAlignment.rightCenter;
      case PopupAlignment.rightTop:
        if (ScreenUtil.screenHeight - buttonRect.top < popupSize.height) {
          return endNeedReverse
              ? PopupAlignment.leftBottom
              : PopupAlignment.rightBottom;
        } else {
          return endNeedReverse
              ? PopupAlignment.leftTop
              : PopupAlignment.rightTop;
        }
      case PopupAlignment.rightBottom:
        if (buttonRect.bottom < popupSize.height) {
          return endNeedReverse
              ? PopupAlignment.leftTop
              : PopupAlignment.rightTop;
        } else {
          return endNeedReverse
              ? PopupAlignment.leftBottom
              : PopupAlignment.rightBottom;
        }
    }
  }

  Rect? _getWidgetRect(GlobalKey key) {
    final renderObj = key.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return null;
    final position = renderObj.localToGlobal(Offset.zero);
    if (!position.isFinite) return null;
    return position & renderObj.size;
  }

  EdgeInsetsGeometry _getOffset() {
    switch (_popupAlignment) {
      case PopupAlignment.bottomCenter:
      case PopupAlignment.bottomStart:
      case PopupAlignment.bottomEnd:
        return EdgeInsets.only(top: _offset);
      case PopupAlignment.topCenter:
      case PopupAlignment.topStart:
      case PopupAlignment.topEnd:
        return EdgeInsets.only(bottom: _offset);
      case PopupAlignment.leftCenter:
      case PopupAlignment.leftTop:
      case PopupAlignment.leftBottom:
        return EdgeInsets.only(right: _offset);
      case PopupAlignment.rightCenter:
      case PopupAlignment.rightTop:
      case PopupAlignment.rightBottom:
        return EdgeInsets.only(left: _offset);
    }
  }

  @override
  void dispose() {
    _popupGeometry.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AppPopup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.popupVisible != widget.popupVisible) {
      setState(() => _visible = widget.popupVisible);
      widget.onPopupVisibleChanged?.call(_visible);
    }
  }
}

class _PopupAnchor extends Aligned {
  final _PopupGeometry geometry;
  final Offset backgroundOffset;

  const _PopupAnchor({
    required super.follower,
    required super.target,
    required super.shiftToWithinBound,
    required this.geometry,
    required this.backgroundOffset,
  });

  @override
  Offset getFollowerOffset({
    required Size followerSize,
    required Size targetSize,
    required Rect theaterRect,
  }) {
    final position = super.getFollowerOffset(
      followerSize: followerSize,
      targetSize: targetSize,
      theaterRect: theaterRect,
    );
    // 使用最终 Portal 定位，并扣除弹层外的间距，转换到背景的局部坐标。
    geometry.updateTargetRect((-position - backgroundOffset) & targetSize);
    return position;
  }

  // flutter_portal 1.1.4 的相等判断遗漏了边界配置，导致原地更新被忽略。
  @override
  bool operator ==(Object other) =>
      other is _PopupAnchor &&
      super == other &&
      shiftToWithinBound.x == other.shiftToWithinBound.x &&
      shiftToWithinBound.y == other.shiftToWithinBound.y &&
      backgroundOffset == other.backgroundOffset &&
      geometry == other.geometry;

  @override
  int get hashCode => Object.hash(
    super.hashCode,
    shiftToWithinBound.x,
    shiftToWithinBound.y,
    backgroundOffset,
    geometry,
  );
}

class _PopupGeometry extends ChangeNotifier {
  Rect? _targetRect;
  bool _notificationPending = false;
  bool _disposed = false;

  /// 触发器在弹层背景坐标系中的边界，不包含进出场动画变换。
  Rect? get targetRectInPopup => _targetRect;

  void updateTargetRect(Rect value) {
    if (_disposed || _targetRect == value) return;
    _targetRect = value;
    if (_notificationPending) return;
    _notificationPending = true;
    // 定位发生在合成阶段，同帧更新合并到帧后，仅通知画笔重绘，不重建弹层。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notificationPending = false;
      if (!_disposed) notifyListeners();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _PopupGeometryScope extends InheritedWidget {
  final _PopupGeometry geometry;

  const _PopupGeometryScope({required this.geometry, required super.child});

  static _PopupGeometry? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_PopupGeometryScope>()
      ?.geometry;

  @override
  bool updateShouldNotify(_PopupGeometryScope oldWidget) =>
      geometry != oldWidget.geometry;
}

typedef ButtonViewBuilder =
    Widget Function(bool popupVisible, VoidCallback onButtonTap);
typedef PopupViewBuilder = Widget Function(VoidCallback dismissPopup);

abstract class PopupBgShape {
  Widget build(PopupAlignment alignment, Rect buttonRect, Widget child);
}

class TwinkleBgShape extends PopupBgShape {
  final double triangleSize;
  final Color bgColor;
  final double radius;

  TwinkleBgShape({
    double? triangleSize,
    this.bgColor = Colors.white,
    double? radius,
  }) : triangleSize = triangleSize ?? 8.r,
       radius = radius ?? 4.r;

  @override
  Widget build(PopupAlignment alignment, Rect buttonRect, Widget child) {
    return Builder(
      builder: (context) => CustomPaint(
        painter: _TwinkleBgPainter(
          bgColor,
          triangleSize,
          alignment,
          buttonRect,
          radius,
          _PopupGeometryScope.maybeOf(context),
        ),
        child: Padding(padding: _getPadding(alignment), child: child),
      ),
    );
  }

  EdgeInsetsGeometry _getPadding(PopupAlignment alignment) {
    switch (alignment) {
      case PopupAlignment.bottomCenter:
      case PopupAlignment.bottomStart:
      case PopupAlignment.bottomEnd:
        return EdgeInsets.only(top: triangleSize);
      case PopupAlignment.topCenter:
      case PopupAlignment.topStart:
      case PopupAlignment.topEnd:
        return EdgeInsets.only(bottom: triangleSize);
      case PopupAlignment.leftCenter:
      case PopupAlignment.leftTop:
      case PopupAlignment.leftBottom:
        return EdgeInsetsDirectional.only(end: triangleSize);
      case PopupAlignment.rightCenter:
      case PopupAlignment.rightTop:
      case PopupAlignment.rightBottom:
        return EdgeInsetsDirectional.only(start: triangleSize);
    }
  }
}

abstract class PopupAnimator {
  Widget build(
    Size popupSize,
    PopupAlignment popupAlignment,
    AlignmentGeometry buttonAlignment,
    double animProgress,
    Widget child,
  );
}

class OpacityScaleAnimator extends PopupAnimator {
  @override
  Widget build(
    Size popupSize,
    PopupAlignment popupAlignment,
    AlignmentGeometry buttonAlignment,
    double animProgress,
    Widget child,
  ) {
    final opacity = Opacity(opacity: animProgress, child: child);
    return _scale(animProgress, popupAlignment, buttonAlignment, opacity);
  }

  Widget _scale(
    double progress,
    PopupAlignment popupAlignment,
    AlignmentGeometry followerAlignment,
    Widget child,
  ) {
    switch (popupAlignment) {
      case PopupAlignment.bottomCenter:
      case PopupAlignment.bottomStart:
      case PopupAlignment.bottomEnd:
      case PopupAlignment.topCenter:
      case PopupAlignment.topStart:
      case PopupAlignment.topEnd:
        return Transform.scale(
          scaleY: progress,
          alignment: followerAlignment,
          child: child,
        );
      case PopupAlignment.leftCenter:
      case PopupAlignment.leftTop:
      case PopupAlignment.leftBottom:
      case PopupAlignment.rightCenter:
      case PopupAlignment.rightTop:
      case PopupAlignment.rightBottom:
        return Transform.scale(
          scaleX: progress,
          alignment: followerAlignment,
          child: child,
        );
    }
  }
}

class OpacityTranslateAnimator extends PopupAnimator {
  @override
  Widget build(
    Size popupSize,
    PopupAlignment popupAlignment,
    AlignmentGeometry buttonAlignment,
    double animProgress,
    Widget child,
  ) {
    final opacity = Opacity(opacity: animProgress, child: child);
    final translate = _translate(
      popupSize,
      animProgress,
      popupAlignment,
      opacity,
    );
    return ClipRect(child: translate);
  }

  Widget _translate(
    Size popupSize,
    double progress,
    PopupAlignment popupAlignment,
    Widget child,
  ) {
    switch (popupAlignment) {
      case PopupAlignment.bottomCenter:
      case PopupAlignment.bottomStart:
      case PopupAlignment.bottomEnd:
        return Transform.translate(
          offset: Offset(0, -popupSize.height * (1 - progress)),
          child: Opacity(opacity: progress, child: child),
        );
      case PopupAlignment.topCenter:
      case PopupAlignment.topStart:
      case PopupAlignment.topEnd:
        return Transform.translate(
          offset: Offset(0, popupSize.height * (1 - progress)),
          child: Opacity(opacity: progress, child: child),
        );
      case PopupAlignment.leftCenter:
      case PopupAlignment.leftTop:
      case PopupAlignment.leftBottom:
        return Transform.translate(
          offset: Offset(popupSize.width * (1 - progress), 0),
          child: Opacity(opacity: progress, child: child),
        );
      case PopupAlignment.rightCenter:
      case PopupAlignment.rightTop:
      case PopupAlignment.rightBottom:
        return Transform.translate(
          offset: Offset(-popupSize.width * (1 - progress), 0),
          child: Opacity(opacity: progress, child: child),
        );
    }
  }
}

class _TwinkleBgPainter extends CustomPainter {
  final Color color;
  final double diameter;
  final double triangle;
  final PopupAlignment alignment;
  final Rect buttonRect;
  final _PopupGeometry? geometry;

  late final Paint _paint = Paint()
    ..color = color
    ..style = PaintingStyle.fill;

  _TwinkleBgPainter(
    this.color,
    this.triangle,
    this.alignment,
    this.buttonRect,
    double? radius,
    this.geometry,
  ) : diameter = (radius ?? 4.r) * 2,
      super(repaint: geometry);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (!_canDrawArrow(size)) {
      // 弹层移到触发器上方或覆盖触发器后，原朝向已不成立，保留完整背景。
      path.addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(diameter / 2),
        ),
      );
    } else {
      switch (alignment) {
        case PopupAlignment.topCenter:
        case PopupAlignment.topStart:
        case PopupAlignment.topEnd:
          _drawArrowDown(path, size);
          break;
        case PopupAlignment.bottomCenter:
        case PopupAlignment.bottomStart:
        case PopupAlignment.bottomEnd:
          _drawArrowUp(path, size);
          break;
        case PopupAlignment.leftCenter:
        case PopupAlignment.leftTop:
        case PopupAlignment.leftBottom:
          _drawArrowRight(path, size);
          break;
        case PopupAlignment.rightCenter:
        case PopupAlignment.rightTop:
        case PopupAlignment.rightBottom:
          _drawArrowLeft(path, size);
          break;
      }
    }

    canvas.drawShadow(path, Colors.black.withAlpha(153), 6.r, true);
    canvas.drawPath(path, _paint);
  }

  bool _canDrawArrow(Size size) {
    final target = geometry?.targetRectInPopup;
    if (target == null) return true;
    return switch (alignment) {
      PopupAlignment.bottomCenter ||
      PopupAlignment.bottomStart ||
      PopupAlignment.bottomEnd => target.bottom <= 0,
      PopupAlignment.topCenter ||
      PopupAlignment.topStart ||
      PopupAlignment.topEnd => target.top >= size.height,
      PopupAlignment.leftCenter ||
      PopupAlignment.leftTop ||
      PopupAlignment.leftBottom => target.left >= size.width,
      PopupAlignment.rightCenter ||
      PopupAlignment.rightTop ||
      PopupAlignment.rightBottom => target.right <= 0,
    };
  }

  double _arrowCenter(Size size, Axis axis) {
    final horizontal = axis == Axis.horizontal;
    final extent = horizontal ? size.width : size.height;
    final targetExtent = horizontal ? buttonRect.width : buttonRect.height;
    final targetCenter = geometry?.targetRectInPopup?.center;
    final center =
        (horizontal ? targetCenter?.dx : targetCenter?.dy) ??
        switch (alignment) {
          PopupAlignment.topStart ||
          PopupAlignment.bottomStart ||
          PopupAlignment.leftTop ||
          PopupAlignment.rightTop => targetExtent / 2,
          PopupAlignment.topEnd ||
          PopupAlignment.bottomEnd ||
          PopupAlignment.leftBottom ||
          PopupAlignment.rightBottom => extent - targetExtent / 2,
          _ => extent / 2,
        };
    final inset = min(diameter / 2 + triangle, extent / 2);
    return center.clamp(inset, extent - inset).toDouble();
  }

  void _drawArrowDown(Path path, Size size) {
    final width = size.width;
    final height = size.height;
    final arrowX = _arrowCenter(size, Axis.horizontal);

    final leftTopCircle = Rect.fromLTWH(0, 0, diameter, diameter);
    final rightTopCircle = Rect.fromLTWH(
      width - diameter,
      0,
      diameter,
      diameter,
    );
    final leftBottomCircle = Rect.fromLTWH(
      0,
      height - diameter - triangle,
      diameter,
      diameter,
    );
    final rightBottomCircle = Rect.fromLTWH(
      width - diameter,
      height - diameter - triangle,
      diameter,
      diameter,
    );

    path
      ..moveTo(diameter / 2, 0)
      ..arcTo(leftTopCircle, -pi / 2, -pi / 2, false)
      ..lineTo(0, height - triangle - diameter / 2)
      ..arcTo(leftBottomCircle, pi, -pi / 2, false)
      ..lineTo(arrowX - triangle * tan(pi / 4), height - triangle)
      ..lineTo(arrowX, height)
      ..lineTo(arrowX + triangle * tan(pi / 4), height - triangle)
      ..lineTo(width - diameter / 2, height - triangle)
      ..arcTo(rightBottomCircle, pi / 2, -pi / 2, false)
      ..lineTo(width, diameter / 2)
      ..arcTo(rightTopCircle, 0, -pi / 2, false)
      ..close();
  }

  void _drawArrowUp(Path path, Size size) {
    final width = size.width;
    final height = size.height;
    final arrowX = _arrowCenter(size, Axis.horizontal);

    final leftTopCircle = Rect.fromLTWH(0, triangle, diameter, diameter);
    final rightTopCircle = Rect.fromLTWH(
      width - diameter,
      triangle,
      diameter,
      diameter,
    );
    final leftBottomCircle = Rect.fromLTWH(
      0,
      height - diameter,
      diameter,
      diameter,
    );
    final rightBottomCircle = Rect.fromLTWH(
      width - diameter,
      height - diameter,
      diameter,
      diameter,
    );

    path
      ..moveTo(arrowX, 0)
      ..lineTo(arrowX - triangle * tan(pi / 4), triangle)
      ..lineTo(diameter / 2, triangle)
      ..arcTo(leftTopCircle, -pi / 2, -pi / 2, false)
      ..lineTo(0, height - diameter / 2)
      ..arcTo(leftBottomCircle, pi, -pi / 2, false)
      ..lineTo(width - diameter / 2, height)
      ..arcTo(rightBottomCircle, pi / 2, -pi / 2, false)
      ..lineTo(width, triangle + diameter / 2)
      ..arcTo(rightTopCircle, 0, -pi / 2, false)
      ..lineTo(arrowX + triangle * tan(pi / 4), triangle)
      ..close();
  }

  void _drawArrowRight(Path path, Size size) {
    final width = size.width;
    final height = size.height;
    final arrowY = _arrowCenter(size, Axis.vertical);

    final topLeftCircle = Rect.fromLTWH(0, 0, diameter, diameter);
    final bottomLeftCircle = Rect.fromLTWH(
      0,
      height - diameter,
      diameter,
      diameter,
    );
    final topRightCircle = Rect.fromLTWH(
      width - triangle - diameter,
      0,
      diameter,
      diameter,
    );
    final bottomRightCircle = Rect.fromLTWH(
      width - triangle - diameter,
      height - diameter,
      diameter,
      diameter,
    );

    path
      ..moveTo(width, arrowY)
      ..lineTo(width - triangle, arrowY - triangle * tan(pi / 4))
      ..lineTo(width - triangle, diameter / 2)
      ..arcTo(topRightCircle, 0, -pi / 2, false)
      ..lineTo(diameter / 2, 0)
      ..arcTo(topLeftCircle, -pi / 2, -pi / 2, false)
      ..lineTo(0, height - diameter / 2)
      ..arcTo(bottomLeftCircle, pi, -pi / 2, false)
      ..lineTo(width - triangle - diameter / 2, height)
      ..arcTo(bottomRightCircle, pi / 2, -pi / 2, false)
      ..lineTo(width - triangle, arrowY + triangle * tan(pi / 4))
      ..close();
  }

  void _drawArrowLeft(Path path, Size size) {
    final width = size.width;
    final height = size.height;
    final arrowY = _arrowCenter(size, Axis.vertical);

    final topLeftCircle = Rect.fromLTWH(triangle, 0, diameter, diameter);
    final bottomLeftCircle = Rect.fromLTWH(
      triangle,
      height - diameter,
      diameter,
      diameter,
    );
    final topRightCircle = Rect.fromLTWH(
      width - diameter,
      0,
      diameter,
      diameter,
    );
    final bottomRightCircle = Rect.fromLTWH(
      width - diameter,
      height - diameter,
      diameter,
      diameter,
    );

    path
      ..moveTo(0, arrowY)
      ..lineTo(triangle, arrowY - triangle * tan(pi / 4))
      ..lineTo(triangle, diameter / 2)
      ..arcTo(topLeftCircle, pi, pi / 2, false)
      ..lineTo(width - diameter / 2, 0)
      ..arcTo(topRightCircle, -pi / 2, pi / 2, false)
      ..lineTo(width, height - diameter / 2)
      ..arcTo(bottomRightCircle, 0, pi / 2, false)
      ..lineTo(triangle + diameter / 2, height)
      ..arcTo(bottomLeftCircle, pi / 2, pi / 2, false)
      ..lineTo(triangle, arrowY + triangle * tan(pi / 4))
      ..close();
  }

  @override
  bool shouldRepaint(covariant _TwinkleBgPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.diameter != diameter ||
      oldDelegate.triangle != triangle ||
      oldDelegate.alignment != alignment ||
      oldDelegate.buttonRect != buttonRect ||
      oldDelegate.geometry != geometry;
}

enum PopupAlignment {
  bottomCenter,
  bottomStart,
  bottomEnd,
  topCenter,
  topStart,
  topEnd,
  leftCenter,
  leftTop,
  leftBottom,
  rightCenter,
  rightTop,
  rightBottom,
}
