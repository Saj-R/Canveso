import 'package:flutter/material.dart';
import '../studio_theme.dart';

/// Non-charging development storefront. Continue grants local test access only.
/// This is deliberately separate from verified production entitlements.
class PaymentScreen extends StatefulWidget {
  final bool coins;
  const PaymentScreen({super.key, this.coins = false});
  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool yearly = false;
  late bool coins;
  int pack = 1;
  @override
  void initState() {
    super.initState();
    coins = widget.coins;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: studioBlue,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth > 700;
          final cards =
              coins
                  ? List.generate(
                    3,
                    (i) => Expanded(
                      child: offer(
                        i == pack,
                        '${[10, 25, 55][i]} coins',
                        '\$${['4.99', '9.99', '19.99'][i]}',
                        'PayPack${[10, 25, 55][i]}',
                        () => setState(() => pack = i),
                      ),
                    ),
                  )
                  : [
                    Expanded(
                      child: offer(
                        !yearly,
                        'Monthly',
                        '\$7.99 / month',
                        'PayMonthly',
                        () => setState(() => yearly = false),
                        subtitle: '20 coins every month',
                      ),
                    ),
                    Expanded(
                      child: offer(
                        yearly,
                        'Yearly',
                        '\$79.99 / year',
                        'PayYearly',
                        () => setState(() => yearly = true),
                        subtitle:
                            '\$6.67 / month, billed yearly\n20 coins every month',
                      ),
                    ),
                  ];
          return DecoratedBox(
            decoration: const BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/PaySky.png'),
                fit: BoxFit.cover,
              ),
            ),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.all(wide ? 24 : 14),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/PayPlusLogo.png',
                        width: wide ? 130 : 78,
                        height: wide ? 95 : 65,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              coins ? 'Add coins' : 'More room to create',
                              style: TextStyle(
                                color: studioInk,
                                fontSize: wide ? 28 : 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              coins
                                  ? 'Turn more photos into coloring pages.'
                                  : 'Turn your photos into coloring pages.',
                              style: TextStyle(
                                color: studioInk,
                                fontSize: wide ? 17 : 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context, false),
                        icon: const Icon(Icons.close, color: studioInk),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 14),
                    child: StudioPanel(
                      padding: EdgeInsets.all(wide ? 28 : 16),
                      child: Column(
                        children: [
                          if (wide)
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: cards,
                              ),
                            )
                          else
                            ...cards.map(
                              (w) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: (w).child,
                              ),
                            ),
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xffeeece8),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              children: [
                                benefit(
                                  'PayCoin',
                                  '1 coin = 1 successful photo conversion',
                                ),
                                benefit(
                                  'PayBook',
                                  coins
                                      ? 'One-time purchase · No subscription'
                                      : 'Premium coloring pages & books',
                                ),
                                benefit(
                                  'PayPrinter',
                                  coins
                                      ? 'Coins never expire'
                                      : 'Create books & printable PDFs',
                                ),
                                if (!coins)
                                  benefit(
                                    'PayStack',
                                    'Unused coins stay in your balance',
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 430),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                StudioButton(
                                  selected: true,
                                  onPressed: () => Navigator.pop(context, true),
                                  child: Center(
                                    child: Text(
                                      coins
                                          ? 'Buy ${[10, 25, 55][pack]} coins · \$${['4.99', '9.99', '19.99'][pack]}'
                                          : 'Continue with ${yearly ? 'Yearly' : 'Monthly'}',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                StudioButton(
                                  color: const Color(0xffc893ee),
                                  onPressed:
                                      () => setState(() => coins = !coins),
                                  child: Center(
                                    child: Text(
                                      coins
                                          ? 'View Plus plans'
                                          : 'Buy coins instead',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed:
                                      () => Navigator.pop(context, false),
                                  child: const Text(
                                    'Keep drawing without a plan',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Test mode: no payment is charged. Continue unlocks features on this device for testing.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: studioInk,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 20,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final name in [
                        'Restore Purchases',
                        'Terms',
                        'Privacy',
                      ])
                        TextButton(
                          onPressed:
                              () => showDialog<void>(
                                context: context,
                                builder:
                                    (_) => AlertDialog(
                                      title: Text(name),
                                      content: Text(
                                        name == 'Restore Purchases'
                                            ? 'Purchases are not active in this test build.'
                                            : 'Final $name will be provided before public release.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed:
                                              () => Navigator.pop(context),
                                          child: const Text('Done'),
                                        ),
                                      ],
                                    ),
                              ),
                          child: Text(
                            name,
                            style: const TextStyle(
                              color: Color(0xff15459e),
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
  Widget offer(
    bool selected,
    String title,
    String price,
    String asset,
    VoidCallback onTap, {
    String? subtitle,
  }) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.all(6),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: selected ? const Color(0xfff4eafa) : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? Colors.purple : Colors.grey.shade400,
          width: selected ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/$asset.png',
            width: 60,
            height: 70,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: studioInk,
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  price,
                  style: const TextStyle(color: studioInk, fontSize: 20),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: const TextStyle(color: studioInk, fontSize: 13),
                  ),
              ],
            ),
          ),
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? Colors.purple : Colors.grey,
          ),
        ],
      ),
    ),
  );
  Widget benefit(String icon, String title) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Image.asset('assets/$icon.png', height: 35, width: 45),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: studioInk, fontSize: 15),
          ),
        ),
      ],
    ),
  );
}
