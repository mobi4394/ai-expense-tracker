import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../providers/transaction_provider.dart';
import '../utils/app_constants.dart';
import '../utils/currency_formatter.dart';

/// Interactive donut/pie chart displaying category-wise expense distribution.
class CategoryDistributionPieChart extends StatefulWidget {
  const CategoryDistributionPieChart({
    super.key,
    required this.categoryTotals,
    required this.currencyCode,
    this.compact = false,
  });

  final Map<String, double> categoryTotals;
  final String currencyCode;
  final bool compact;

  @override
  State<CategoryDistributionPieChart> createState() =>
      _CategoryDistributionPieChartState();
}

class _CategoryDistributionPieChartState
    extends State<CategoryDistributionPieChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = widget.categoryTotals.entries
        .where((e) => e.value > 0)
        .toList();
    final total = entries.fold<double>(0.0, (sum, e) => sum + e.value);

    if (entries.isEmpty || total <= 0) {
      return const SizedBox.shrink();
    }

    final displayEntries = entries.length > 6
        ? [
            ...entries.take(5),
            MapEntry(
              'Other Categories',
              entries.skip(5).fold<double>(0.0, (s, e) => s + e.value),
            ),
          ]
        : entries;

    final chartHeight = widget.compact ? 170.0 : 210.0;

    return Column(
      children: [
        SizedBox(
          height: chartHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      if (!event.isInterestedForInteractions ||
                          response == null ||
                          response.touchedSection == null) {
                        if (_touchedIndex != -1) {
                          setState(() => _touchedIndex = -1);
                        }
                        return;
                      }
                      final idx = response.touchedSection!.touchedSectionIndex;
                      if (_touchedIndex != idx) {
                        setState(() => _touchedIndex = idx);
                      }
                    },
                  ),
                  sectionsSpace: 2.5,
                  centerSpaceRadius: widget.compact ? 44 : 54,
                  sections: List.generate(displayEntries.length, (i) {
                    final entry = displayEntries[i];
                    final isTouched = i == _touchedIndex;
                    final percent = (entry.value / total) * 100;
                    final color = entry.key == 'Other Categories'
                        ? const Color(0xFF64748B)
                        : AppConstants.colorForCategory(entry.key);

                    return PieChartSectionData(
                      color: color,
                      value: entry.value,
                      title: percent >= 8 ? '${percent.toStringAsFixed(0)}%' : '',
                      radius: isTouched
                          ? (widget.compact ? 42 : 52)
                          : (widget.compact ? 35 : 44),
                      titleStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    );
                  }),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _touchedIndex >= 0 && _touchedIndex < displayEntries.length
                        ? displayEntries[_touchedIndex].key
                        : 'Total',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.brightness == Brightness.dark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    CurrencyFormatter.formatCompact(
                      _touchedIndex >= 0 && _touchedIndex < displayEntries.length
                          ? displayEntries[_touchedIndex].value
                          : total,
                      currencyCode: widget.currencyCode,
                      includeSymbol: true,
                    ),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: List.generate(displayEntries.length, (i) {
            final entry = displayEntries[i];
            final pct = (entry.value / total) * 100;
            final color = entry.key == 'Other Categories'
                ? const Color(0xFF64748B)
                : AppConstants.colorForCategory(entry.key);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${entry.key} (${pct.toStringAsFixed(0)}%)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            );
          }),
        ),
      ],
    );
  }
}

/// Bar chart visualizing monthly expenses (or grouped income vs expense) across recent months.
class MonthlySpendingBarChart extends StatelessWidget {
  const MonthlySpendingBarChart({
    super.key,
    required this.monthlyFlows,
    required this.currencyCode,
    this.showIncomeComparison = false,
    this.height = 200,
  });

  final List<MonthlyCashFlow> monthlyFlows;
  final String currencyCode;
  final bool showIncomeComparison;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondaryText = theme.brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.lightTextSecondary;

    double maxVal = 0.0;
    for (final flow in monthlyFlows) {
      maxVal = math.max(maxVal, flow.expense);
      if (showIncomeComparison) {
        maxVal = math.max(maxVal, flow.income);
      }
    }
    final chartMaxY = maxVal <= 0 ? 1000.0 : maxVal * 1.22;

    return Column(
      children: [
        if (showIncomeComparison) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _LegendDot(color: AppTheme.incomeGreen, label: 'Income'),
              const SizedBox(width: 16),
              _LegendDot(color: AppTheme.expenseRed, label: 'Expenses'),
            ],
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: height,
          child: BarChart(
            BarChartData(
              maxY: chartMaxY,
              minY: 0,
              alignment: BarChartAlignment.spaceAround,
              barTouchData: BarTouchData(
                enabled: true,
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => AppTheme.primaryNavy,
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final flow = monthlyFlows[group.x];
                    final kind = showIncomeComparison
                        ? (rodIndex == 0 ? 'Income' : 'Expense')
                        : 'Spent';
                    return BarTooltipItem(
                      '${flow.shortLabel} $kind\n${CurrencyFormatter.format(rod.toY, currencyCode: currencyCode)}',
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) {
                      if (value == 0 || value == meta.max) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        CurrencyFormatter.formatCompact(value),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: secondaryText,
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (value, meta) {
                      final idx = value.toInt();
                      if (idx < 0 || idx >= monthlyFlows.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          monthlyFlows[idx].shortLabel,
                          style: TextStyle(
                            fontSize: 11,
                            color: secondaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: chartMaxY / 4,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: theme.colorScheme.outlineVariant,
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              borderData: FlBorderData(show: false),
              barGroups: List.generate(monthlyFlows.length, (i) {
                final flow = monthlyFlows[i];
                if (showIncomeComparison) {
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 4,
                    barRods: [
                      BarChartRodData(
                        toY: flow.income,
                        width: 10,
                        color: AppTheme.incomeGreen,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(5),
                        ),
                      ),
                      BarChartRodData(
                        toY: flow.expense,
                        width: 10,
                        color: AppTheme.expenseRed,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(5),
                        ),
                      ),
                    ],
                  );
                }
                final isLatest = i == monthlyFlows.length - 1;
                return BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: flow.expense,
                      width: 18,
                      color: isLatest
                          ? AppTheme.secondaryEmerald
                          : (theme.brightness == Brightness.dark
                              ? const Color(0xFF3B82F6)
                              : AppTheme.primaryNavy),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(7),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bar chart showing spending totals by weekday (Mon–Sun).
class WeeklySpendingBarChart extends StatelessWidget {
  const WeeklySpendingBarChart({
    super.key,
    required this.weekdayTotals,
    required this.currencyCode,
  });

  final Map<int, double> weekdayTotals;
  final String currencyCode;

  static const _labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondaryText = theme.brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.lightTextSecondary;

    final maxVal = weekdayTotals.values.fold<double>(
      0.0,
      (prev, val) => math.max(prev, val),
    );
    final chartMaxY = maxVal <= 0 ? 1000.0 : maxVal * 1.25;

    return SizedBox(
      height: 190,
      child: BarChart(
        BarChartData(
          maxY: chartMaxY,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => AppTheme.primaryNavy,
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                return BarTooltipItem(
                  '${_labels[group.x]}\n${CurrencyFormatter.format(rod.toY, currencyCode: currencyCode)}',
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (value, meta) {
                  if (value == 0 || value == meta.max) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    CurrencyFormatter.formatCompact(value),
                    style: TextStyle(fontSize: 10.5, color: secondaryText),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= _labels.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _labels[idx],
                      style: TextStyle(
                        fontSize: 11,
                        color: secondaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: chartMaxY / 4,
            getDrawingHorizontalLine: (_) => FlLine(
              color: theme.colorScheme.outlineVariant,
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
          ),
          borderData: FlBorderData(show: false),
          barGroups: List.generate(7, (i) {
            final value = weekdayTotals[i + 1] ?? 0.0;
            final isHighest = value > 0 && value >= maxVal;
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: value,
                  width: 16,
                  color: isHighest
                      ? AppTheme.warningOrange
                      : AppTheme.infoBlue,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// Visual horizontal comparison bar for total income vs total expenses in a period.
class IncomeVsExpenseComparisonBar extends StatelessWidget {
  const IncomeVsExpenseComparisonBar({
    super.key,
    required this.income,
    required this.expense,
    required this.currencyCode,
  });

  final double income;
  final double expense;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = income + expense;
    final incomeRatio = total > 0 ? (income / total) : 0.5;
    final expenseRatio = total > 0 ? (expense / total) : 0.5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _PeriodStat(
                label: 'Income',
                amount: CurrencyFormatter.format(
                  income,
                  currencyCode: currencyCode,
                ),
                percent: total > 0
                    ? '${(incomeRatio * 100).toStringAsFixed(0)}%'
                    : '0%',
                color: AppTheme.incomeGreen,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _PeriodStat(
                label: 'Expenses',
                amount: CurrencyFormatter.format(
                  expense,
                  currencyCode: currencyCode,
                ),
                percent: total > 0
                    ? '${(expenseRatio * 100).toStringAsFixed(0)}%'
                    : '0%',
                color: AppTheme.expenseRed,
                alignEnd: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 14,
            child: total <= 0
                ? Container(color: theme.colorScheme.outlineVariant)
                : Row(
                    children: [
                      if (income > 0)
                        Expanded(
                          flex: math.max(1, (incomeRatio * 1000).round()),
                          child: Container(color: AppTheme.incomeGreen),
                        ),
                      if (income > 0 && expense > 0) const SizedBox(width: 2),
                      if (expense > 0)
                        Expanded(
                          flex: math.max(1, (expenseRatio * 1000).round()),
                          child: Container(color: AppTheme.expenseRed),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _PeriodStat extends StatelessWidget {
  const _PeriodStat({
    required this.label,
    required this.amount,
    required this.percent,
    required this.color,
    this.alignEnd = false,
  });

  final String label;
  final String amount;
  final String percent;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '$label ($percent)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          amount,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}
