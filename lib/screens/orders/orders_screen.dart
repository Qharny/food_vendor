import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../utils/app_colors.dart';
import '../../models/vendor_order.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  // Mock data for orders
  final List<VendorOrder> _mockOrders = [
    VendorOrder(
      id: '#1042',
      customerName: 'Alice Smith',
      items: ['2x Classic Burger', '1x Fries'],
      totalAmount: 24.50,
      status: 'new',
      orderTime: DateTime.now().subtract(const Duration(minutes: 5)),
      customerNotes: 'No onions please',
    ),
    VendorOrder(
      id: '#1043',
      customerName: 'Bob Jones',
      items: ['1x Veggie Wrap', '1x Soda'],
      totalAmount: 12.00,
      status: 'new',
      orderTime: DateTime.now().subtract(const Duration(minutes: 1)),
    ),
    VendorOrder(
      id: '#1040',
      customerName: 'Charlie Brown',
      items: ['1x Family Meal Deal'],
      totalAmount: 45.00,
      status: 'preparing',
      orderTime: DateTime.now().subtract(const Duration(minutes: 15)),
    ),
    VendorOrder(
      id: '#1038',
      customerName: 'Diana Prince',
      items: ['1x Caesar Salad'],
      totalAmount: 9.50,
      status: 'ready',
      orderTime: DateTime.now().subtract(const Duration(minutes: 25)),
    ),
    VendorOrder(
      id: '#1035',
      customerName: 'Evan Wright',
      items: ['2x Pizza Margherita'],
      totalAmount: 32.00,
      status: 'delivered',
      orderTime: DateTime.now().subtract(const Duration(hours: 1)),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: Text(
            'Order Management',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.bold,
              color: AppColors.textMain,
            ),
          ),
          bottom: TabBar(
            isScrollable: true,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            labelStyle: GoogleFonts.inter(fontWeight: FontWeight.bold),
            tabs: const [
              Tab(text: 'New'),
              Tab(text: 'Preparing'),
              Tab(text: 'Ready'),
              Tab(text: 'Delivered'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildOrderList('new'),
            _buildOrderList('preparing'),
            _buildOrderList('ready'),
            _buildOrderList('delivered'),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderList(String status) {
    final filteredOrders = _mockOrders.where((o) => o.status == status).toList();

    if (filteredOrders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: AppColors.textSecondary.withOpacity(0.5)),
            const SizedBox(height: 16),
            Text(
              'No $status orders',
              style: GoogleFonts.inter(fontSize: 18, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: filteredOrders.length,
      itemBuilder: (context, index) {
        return _buildOrderCard(filteredOrders[index]);
      },
    );
  }

  Widget _buildOrderCard(VendorOrder order) {
    // Determine the primary action based on status
    String actionText = '';
    switch (order.status) {
      case 'new':
        actionText = 'Accept Order';
        break;
      case 'preparing':
        actionText = 'Mark as Ready';
        break;
      case 'ready':
        actionText = 'Mark Delivered';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                order.id,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.primary,
                ),
              ),
              Text(
                '₵${order.totalAmount.toStringAsFixed(2)}',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: AppColors.textMain,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            order.customerName,
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w600,
              fontSize: 18,
              color: AppColors.textMain,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            order.items.join(', '),
            style: GoogleFonts.inter(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
          if (order.customerNotes != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.secondary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.notes, size: 16, color: AppColors.secondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.customerNotes!,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: AppColors.textMain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (actionText.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (order.status == 'new') ...[
                  TextButton(
                    onPressed: () {},
                    child: Text(
                      'Reject',
                      style: GoogleFonts.inter(color: Colors.red),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(actionText, style: GoogleFonts.inter(color: Colors.white)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
