import 'package:flutter/material.dart';

/// Adds side and bottom safe insets to a route list below an AppBar.
EdgeInsets routeListPadding(BuildContext context) =>
    MediaQuery.paddingOf(context).copyWith(top: 0) + const EdgeInsets.all(20);
