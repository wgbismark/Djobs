import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:djobs/core/data/models.dart';
import 'package:djobs/customer/state/job_store.dart';
import 'package:djobs/customer/screens/estimates/estimates_screen.dart';
import 'package:djobs/customer/screens/tracking/tracking_screen.dart';

/// Opens the right screen for the active job (estimates while open, else tracking).
void openCurrentJob(BuildContext context) {
  final job = context.read<JobStore>().job;
  if (job == null) return;
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => job.status == JobStatus.open ? EstimatesScreen() : TrackingScreen()));
}
