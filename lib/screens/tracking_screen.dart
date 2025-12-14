// ignore_for_file: avoid_print

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TrackingScreen extends StatefulWidget {
  final String orderId;

  const TrackingScreen({super.key, required this.orderId});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final _supabase = Supabase.instance.client;
  
  // Koordinat Default (Malang - UMM) - Ubah sesuai lokasi default outletmu
  LatLng _courierLocation = const LatLng(-7.921345, 112.599231);
  LatLng? _userLocation; // Nanti diambil dari data order (alamat user)
  
  bool _isLoading = true;
  String? _courierName;
  String? _courierPhone;
  String _status = 'Menunggu...';
  
  final MapController _mapController = MapController();
  StreamSubscription? _courierSubscription;

  @override
  void initState() {
    super.initState();
    _fetchOrderAndCourier();
  }

  @override
  void dispose() {
    _courierSubscription?.cancel();
    super.dispose();
  }

  // 1. Ambil Data Order & Siapa Kurirnya
  Future<void> _fetchOrderAndCourier() async {
    try {
      // Ambil data order untuk tahu lokasi user & ID kurir
      final orderData = await _supabase
          .from('orders')
          .select('latitude, longitude, courier_id, status, couriers(name, phone, current_lat, current_lng)')
          .eq('id', widget.orderId)
          .single();

      if (orderData['latitude'] != null && orderData['longitude'] != null) {
        _userLocation = LatLng(orderData['latitude'], orderData['longitude']);
      }

      final courierData = orderData['couriers']; // Data kurir dari relasi (join)
      final courierId = orderData['courier_id'];

      if (courierId != null && courierData != null) {
        setState(() {
          _courierName = courierData['name'];
          _courierPhone = courierData['phone'];
          _status = orderData['status'] == 'delivery' ? 'Sedang Mengantar' : 'Menjemput';
          
          // Set posisi awal kurir
          if (courierData['current_lat'] != null) {
            _courierLocation = LatLng(courierData['current_lat'], courierData['current_lng']);
          }
          _isLoading = false;
        });

        // 2. Mulai Live Tracking (Subscribe ke tabel couriers)
        _subscribeToCourierLocation(courierId);
        
      } else {
        setState(() {
          _status = "Belum ada kurir";
          _isLoading = false;
        });
      }
    } catch (e) {
      print("Error fetch tracking: $e");
      setState(() => _isLoading = false);
    }
  }

  // 3. Fungsi Ajaib: Mendengarkan Pergerakan Kurir Realtime
  void _subscribeToCourierLocation(int courierId) {
    print("📡 Mulai memantau kurir ID: $courierId");
    
    _courierSubscription = _supabase
        .from('couriers')
        .stream(primaryKey: ['id'])
        .eq('id', courierId)
        .listen((List<Map<String, dynamic>> data) {
          if (data.isNotEmpty) {
            final courier = data.first;
            if (courier['current_lat'] != null && courier['current_lng'] != null) {
              final newLocation = LatLng(courier['current_lat'], courier['current_lng']);
              
              print("📍 Kurir bergerak ke: $newLocation");
              
              setState(() {
                _courierLocation = newLocation;
              });

              // Opsional: Gerakkan kamera peta agar mengikuti kurir
              _mapController.move(newLocation, 15.0);
            }
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lacak Pesanan'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                // --- PETA ---
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _courierLocation, // Fokus awal ke kurir
                    initialZoom: 14.5,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.laundry3b.user',
                    ),
                    MarkerLayer(
                      markers: [
                        // Marker User (Rumah)
                        if (_userLocation != null)
                          Marker(
                            point: _userLocation!,
                            width: 80,
                            height: 80,
                            child: const Column(
                              children: [
                                Icon(Icons.home, color: Colors.blue, size: 40),
                                Text("Saya", style: TextStyle(fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),

                        // Marker Kurir (Motor)
                        Marker(
                          point: _courierLocation,
                          width: 80,
                          height: 80,
                          child: const Column(
                            children: [
                              Icon(Icons.delivery_dining, color: Colors.red, size: 40), // Ikon Motor/Kurir
                              // Text("Kurir", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // --- INFO KURIR (DI BAWAH) ---
                Positioned(
                  bottom: 20,
                  left: 20,
                  right: 20,
                  child: Card(
                    elevation: 5,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                radius: 25,
                                backgroundColor: Colors.blue,
                                child: Icon(Icons.person, color: Colors.white),
                              ),
                              const SizedBox(width: 15),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _courierName ?? "Mencari Driver...",
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    Text(
                                      _status,
                                      style: TextStyle(color: Colors.grey[600]),
                                    ),
                                  ],
                                ),
                              ),
                              if (_courierPhone != null)
                                IconButton(
                                  icon: const Icon(Icons.phone, color: Colors.green),
                                  onPressed: () {
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}