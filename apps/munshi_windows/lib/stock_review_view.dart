import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'access_cubit.dart';
import 'strings.dart';

class StockReviewView extends StatelessWidget {
  final AccessState state;
  const StockReviewView({super.key, required this.state});
  String bucket(String value) =>
      value == 'saleable' ? S.stockSaleable : S.stockQuarantine;
  @override
  Widget build(BuildContext context) {
    final review = state.stock!;
    final access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(S.stockReview, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        Text(
          review.product.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        SelectableText(review.product.id),
        Text('${S.stockAsOf}: ${review.asOf}'),
        const SizedBox(height: 16),
        if (state.error != null)
          Text(
            S.stockFailed,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text(S.stockBucket)),
              DataColumn(label: Text(S.stockQuantity), numeric: true),
              DataColumn(label: Text(S.baseUnit)),
              DataColumn(label: Text(S.stockCost), numeric: true),
            ],
            rows: [
              for (final position in review.positions)
                DataRow(
                  cells: [
                    DataCell(Text(bucket(position.bucket))),
                    DataCell(Text('${position.quantityBase}')),
                    DataCell(Text(review.product.baseUnit)),
                    DataCell(Text(formatMoney(position.valuePaisa))),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(review.hasMovements ? S.stockHasMovements : S.stockNoMovements),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text(S.stockDate)),
              DataColumn(label: Text(S.stockMovement)),
              DataColumn(label: Text(S.stockBucket)),
              DataColumn(label: Text(S.stockChange), numeric: true),
              DataColumn(label: Text(S.baseUnit)),
              DataColumn(label: Text(S.stockCostChange), numeric: true),
              DataColumn(label: Text(S.stockSource)),
              DataColumn(label: Text(S.stockActor)),
            ],
            rows: [
              for (final movement in review.movements)
                DataRow(
                  cells: [
                    DataCell(Text(movement.date)),
                    DataCell(Text(movement.role)),
                    DataCell(Text(bucket(movement.bucket))),
                    DataCell(Text('${movement.quantityBase}')),
                    DataCell(Text(review.product.baseUnit)),
                    DataCell(Text(formatMoney(movement.valuePaisa))),
                    DataCell(SelectableText(movement.documentId)),
                    DataCell(Text(movement.actor)),
                  ],
                ),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: state.busy
              ? null
              : () => access.openStockOpening(review.product.id),
          child: const Text(S.stockOpening),
        ),
        OutlinedButton(
          onPressed: state.busy
              ? null
              : () => access.openStockLoss(review.product.id),
          child: const Text(S.stockLoss),
        ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              onPressed: state.busy
                  ? null
                  : () => access.openStock(review.product.id),
              child: const Text(S.stockFirst),
            ),
            if (review.nextId != null)
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => access.openStock(
                        review.product.id,
                        afterId: review.nextId,
                      ),
                child: const Text(S.stockNext),
              ),
            TextButton(
              onPressed: state.busy ? null : () => access.openCatalogue(),
              child: const Text(S.backProducts),
            ),
          ],
        ),
      ],
    );
  }
}
