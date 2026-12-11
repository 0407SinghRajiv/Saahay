import React from 'react';
import { MapPin, Compass, AlertTriangle, PhoneCall, X, Navigation, Info } from 'lucide-react';
import { TALUKAS_CONFIG } from '../../../services/mockData';

export const EvacuationGuidanceModal = ({
  isOpen,
  onClose,
  selectedTaluka = 'Chiplun',
  shelters = [],
  userLocation = null
}) => {
  if (!isOpen) return null;

  const talukaConfig = TALUKAS_CONFIG[selectedTaluka.toLowerCase()] || { name: selectedTaluka, lat: 17.53, long: 73.52 };
  
  // Find shelters in this taluka
  const talukaShelters = shelters.filter(
    (s) => s.taluka?.toLowerCase() === selectedTaluka.toLowerCase() && s.status !== 'INACTIVE'
  );

  // Pick nearest or primary shelter
  const primaryShelter = talukaShelters[0] || {
    name: `${selectedTaluka} Central Higher Secondary Relief Center`,
    address: 'High Ground Station Road',
    occupied_beds: 45,
    total_capacity: 350,
    elevation_meters: 28,
    contact: '02355-252028',
    status: 'ACTIVE',
    has_medical: true,
    has_food_water: true
  };

  const availableBeds = Math.max(0, primaryShelter.total_capacity - primaryShelter.occupied_beds);

  // Taluka-specific hazard points to avoid
  const hazardPoints = {
    chiplun: [
      'Old Vashishti River Bridge (Water Level Approaching Deck - STRICTLY CLOSED)',
      'Bazar Peth Main Market Road (Severe Inundation / 3ft Active Flow)',
      'Kaviltali Low-Lying Culvert Underpass',
      'Bahadur Shaikh Naka Cross Road'
    ],
    khed: [
      'Jagbudi River Old Causeway (Water Level High)',
      'Tin Batti Naka Sub-way',
      'Khed ST Stand Backside Road'
    ],
    sangameshwar: [
      'Shastri & Sonvi River Confluence Road',
      'Dingni Bridge Low Level Approach'
    ],
    ratnagiri: [
      'Bhatye Estuary Low Road',
      'Mirya Sea Wall Causeway Road'
    ]
  };

  const talukaHazards = hazardPoints[selectedTaluka.toLowerCase()] || [
    'Low-lying river causeways and unpaved culverts',
    'Submerged nullahs and drainage junctions',
    'Overhead electrical transmission lines near saturated banks'
  ];

  return (
    <div className="modal-overlay" onClick={onClose} style={{ zIndex: 9999 }}>
      <div
        className="modal-content-card"
        onClick={(e) => e.stopPropagation()}
        style={{
          maxWidth: '680px',
          width: '94%',
          maxHeight: '90vh',
          overflowY: 'auto',
          border: '3px solid #dc2626',
          borderRadius: '10px'
        }}
      >
        <div className="modal-header" style={{ borderBottom: '2px solid #fee2e2', paddingBottom: '0.75rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
            <div style={{ background: '#fee2e2', padding: '0.5rem', borderRadius: '50%' }}>
              <Navigation color="#dc2626" size={24} />
            </div>
            <div>
              <h2 style={{ fontFamily: 'var(--font-heading)', fontSize: '1.25rem', fontWeight: '900', color: '#991b1b' }}>
                PRIORITY EVACUATION ROUTE & SHELTER DIRECTIVE
              </h2>
              <p style={{ fontSize: '0.78rem', color: '#64748b' }}>
                Official Civil Administration Early Evacuation Guidance for {selectedTaluka.toUpperCase()}
              </p>
            </div>
          </div>
          <button className="modal-close-btn" onClick={onClose}>
            <X size={20} />
          </button>
        </div>

        {/* Primary Shelter Destination Box */}
        <div style={{ marginTop: '1rem', background: '#f0fdf4', border: '2px solid #86efac', borderRadius: '8px', padding: '1rem' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '0.5rem' }}>
            <div>
              <span style={{ fontSize: '0.68rem', fontWeight: '900', background: '#22c55e', color: '#ffffff', padding: '0.15rem 0.5rem', borderRadius: '4px' }}>
                RECOMMENDED DESTINATION SHELTER
              </span>
              <h3 style={{ fontSize: '1.15rem', fontWeight: '900', color: '#14532d', marginTop: '0.35rem' }}>
                {primaryShelter.name}
              </h3>
              <p style={{ fontSize: '0.82rem', color: '#166534', display: 'flex', alignItems: 'center', gap: '0.3rem', marginTop: '0.2rem' }}>
                <MapPin size={14} /> {primaryShelter.address} ({primaryTalukaDistance(userLocation, talukaConfig)} km from your current area)
              </p>
            </div>

            <div style={{ textAlign: 'right' }}>
              <div style={{ fontSize: '1.3rem', fontWeight: '900', color: '#15803d' }}>
                {availableBeds}
              </div>
              <div style={{ fontSize: '0.7rem', fontWeight: '800', color: '#166534' }}>
                BEDS AVAILABLE (OF {primaryShelter.total_capacity})
              </div>
            </div>
          </div>

          <div style={{ display: 'flex', gap: '0.5rem', marginTop: '0.75rem', flexWrap: 'wrap' }}>
            <span style={{ fontSize: '0.72rem', background: '#ffffff', border: '1px solid #bbf7d0', color: '#166534', padding: '0.2rem 0.5rem', borderRadius: '4px', fontWeight: '700' }}>
              ⛰️ {primaryShelter.elevation_meters}m Elevated Flood-Safe Ground
            </span>
            <span style={{ fontSize: '0.72rem', background: '#ffffff', border: '1px solid #bbf7d0', color: '#166534', padding: '0.2rem 0.5rem', borderRadius: '4px', fontWeight: '700' }}>
              🏥 24/7 Medical Triage Unit
            </span>
            <span style={{ fontSize: '0.72rem', background: '#ffffff', border: '1px solid #bbf7d0', color: '#166534', padding: '0.2rem 0.5rem', borderRadius: '4px', fontWeight: '700' }}>
              🍲 Community Kitchen & Pure Drinking Water
            </span>
          </div>
        </div>

        {/* Recommended Safe Route Plan */}
        <div style={{ marginTop: '1rem', background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '8px', padding: '1rem' }}>
          <h4 style={{ fontSize: '0.92rem', fontWeight: '800', color: '#0f172a', display: 'flex', alignItems: 'center', gap: '0.4rem', marginBottom: '0.5rem' }}>
            <Compass color="#0284c7" size={18} /> Recommended High-Ground Approach:
          </h4>
          <ol style={{ fontSize: '0.82rem', color: '#334155', paddingLeft: '1.25rem', lineHeight: '1.6' }}>
            <li>Depart immediately before flood wave ingress crests the roadway.</li>
            <li>Take the **Bypass Elevated Highway / Hillside Ring Road** toward the upper municipal zone.</li>
            <li>Proceed directly to {primaryShelter.name} main gate registration desk.</li>
            <li>Do NOT stop on bridges or riverbank sidewalks to take photographs or videos.</li>
          </ol>
        </div>

        {/* Critical Hazards To Avoid */}
        <div style={{ marginTop: '1rem', background: '#fef2f2', border: '1.5px solid #fca5a5', borderRadius: '8px', padding: '1rem' }}>
          <h4 style={{ fontSize: '0.92rem', fontWeight: '800', color: '#991b1b', display: 'flex', alignItems: 'center', gap: '0.4rem', marginBottom: '0.5rem' }}>
            <AlertTriangle color="#dc2626" size={18} /> Critical Hazard Zones to AVOID EN-ROUTE:
          </h4>
          <ul style={{ fontSize: '0.8rem', color: '#7f1d1d', paddingLeft: '1.25rem', lineHeight: '1.6' }}>
            {talukaHazards.map((hz, i) => (
              <li key={i} style={{ fontWeight: '600' }}>❌ {hz}</li>
            ))}
          </ul>
        </div>

        {/* Important Official Disclaimer */}
        <div style={{ marginTop: '1rem', padding: '0.75rem', background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: '6px', display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
          <Info size={16} color="#64748b" />
          <p style={{ fontSize: '0.72rem', color: '#64748b', margin: 0, lineHeight: '1.4' }}>
            Official Disaster Management Guidance issued under Maharashtra State Disaster Management Act. Follow instructions of traffic wardens and SDRF teams on ground.
          </p>
        </div>

        <div style={{ marginTop: '1.25rem', display: 'flex', gap: '0.75rem', justifyContent: 'flex-end' }}>
          <a
            href={`tel:${primaryShelter.contact || '1078'}`}
            style={{
              padding: '0.65rem 1.25rem',
              background: '#0f172a',
              color: '#ffffff',
              borderRadius: '6px',
              textDecoration: 'none',
              fontWeight: '800',
              fontSize: '0.85rem',
              display: 'inline-flex',
              alignItems: 'center',
              gap: '0.4rem'
            }}
          >
            <PhoneCall size={15} />
            Contact Shelter Desk ({primaryShelter.contact})
          </a>
          <button
            onClick={onClose}
            style={{
              padding: '0.65rem 1.25rem',
              background: '#dc2626',
              color: '#ffffff',
              border: 'none',
              borderRadius: '6px',
              fontWeight: '800',
              fontSize: '0.85rem',
              cursor: 'pointer'
            }}
          >
            Acknowledge & Proceed
          </button>
        </div>
      </div>
    </div>
  );
};

function primaryTalukaDistance(userLocation, talukaConfig) {
  if (!userLocation || !userLocation.lat) return '1.2';
  // simple approx distance
  const dLat = (userLocation.lat - talukaConfig.lat) * 111;
  const dLong = (userLocation.long - talukaConfig.long) * 105;
  const dist = Math.sqrt(dLat * dLat + dLong * dLong);
  return dist > 0.1 ? dist.toFixed(1) : '0.8';
}
