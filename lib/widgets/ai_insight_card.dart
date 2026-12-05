import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../services/ai_insights_service.dart';

/// Displays an offline financial insight with severity color, data badge, and tip.
class AiInsightCard extends StatelessWidget {
  const AiInsightCard({
    super.key,
    required this.insight,
  });

  final FinancialInsight insight;

  Color _accentColor() {
    switch (insight.severity) {
      case InsightSeverity.positive:
        return AppTheme.secondaryEmerald;
      case InsightSeverity.warning:
        return AppTheme.warningOrange;
      case InsightSeverity.alert:
        return AppTheme.expenseRed;
      case InsightSeverity.info:
        return AppTheme.infoBlue;
    }
  }

  IconData _icon() {
    switch (insight.severity) {
      case InsightSeverity.positive:
        return Icons.trending_down_rounded;
      case InsightSeverity.warning:
        return Icons.lightbulb_outline_rounded;
      case InsightSeverity.alert:
        return Icons.warning_amber_rounded;
      case InsightSeverity.info:
        return Icons.auto_awesome_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accentColor();
    final secondaryText = theme.brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.lightTextSecondary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: 0.35),
          width: 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_icon(), color: accent, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  insight.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: (insight.isEstimate ? AppTheme.warningOrange : accent)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  insight.isEstimate ? 'Estimate' : 'Actual',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: insight.isEstimate ? AppTheme.warningOrange : accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            insight.message,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.tips_and_updates_outlined,
                  size: 16,
                  color: accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    insight.recommendation,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondaryText,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
