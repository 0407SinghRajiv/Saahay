import React, { useState, useEffect } from 'react';
import { Waves, Download, Layers } from 'lucide-react';
import { fetchSimulationData } from '../../../services/api';

export const AuthoritySimulationEngine = ({
  selectedTaluka = 'Chiplun',
  onSimulationChange = null
}) => {
  const [timeStep, setTimeStep] = useState(0);
  const [simData, setSimData] = useState(null);
  const [issuedAdvisory, setIssuedAdvisory] = useState(false);

  useEffect(() => {
    const loadSim = async () => {
      const data = await fetchSimulationData(selectedTaluka, timeStep);
      setSimData(data);
      if (onSimulationChange) {
        onSimulationChange({
          polygon: data.inundation_polygon || data.polygon_coords || [],
          details: data
        });
      }
    };
    loadSim();
  }, [selectedTaluka, timeStep, onSimulationChange]);

  const handleExportGeoJSON = () => {
    if (!simData) return;
    const geojson = {
      type: "FeatureCollection",
      features: [
        {
          type: "Feature",
          properties: {
            taluka: simData.taluka,
            time_step: simData.time_step,
            water_rise_meters: simData.water_rise_meters,
            impacted_pop: simData.total_impacted_population
          },
          geometry: {
            type: "Polygon",
            coordinates: [simData.inundation_polygon?.map(p => [p[1], p[0]]) || []]
          }
        }
      ]
    };
    const blob = new Blob([JSON.stringify(geojson, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `flood_simulation_${selectedTaluka}_${simData.time_step}.geojson`;
    a.click();
  };

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header">
        <div>
          <h2 className="auth-panel-title">
            <Waves color="#0284c7" size={22} />
            Hydrodynamic Flood Spread Simulation Engine (DEM Flow Model)
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            Flagship Feature: Simulates progressive flood inundation across Bhuvan/SRTM 30m Digital Elevation Models triggered by live Open-Meteo rainfall.
          </p>
        </div>

        <button
          onClick={handleExportGeoJSON}
          style={{
            background: '#ffffff',
            border: '1.5px solid #0284c7',
            color: '#0284c7',
            padding: '0.4rem 0.8rem',
            borderRadius: '6px',
            fontSize: '0.75rem',
            fontWeight: '700',
            cursor: 'pointer',
            display: 'flex',
            alignItems: 'center',
            gap: '0.35rem'
          }}
        >
          <Download size={14} /> Export GeoJSON
        </button>
      </div>

      {/* Step Selector */}
      <div style={{ background: '#f8fafc', border: '1.5px solid #cbd5e1', borderRadius: '8px', padding: '1rem 1.25rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '1rem', marginBottom: '1.25rem' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
          <Layers size={16} color="#0284c7" />
          <span style={{ fontSize: '0.82rem', fontFamily: 'var(--font-mono)', color: '#0f172a', fontWeight: '800' }}>
            SIMULATION TIMESTEP ({selectedTaluka.toUpperCase()}):
          </span>
        </div>

        <div style={{ display: 'flex', gap: '0.5rem' }}>
          <button
            onClick={() => setTimeStep(0)}
            style={{
              background: timeStep === 0 ? '#0284c7' : '#ffffff',
              color: timeStep === 0 ? '#ffffff' : '#475569',
              border: '1.5px solid #cbd5e1',
              padding: '0.45rem 1rem',
              borderRadius: '6px',
              fontFamily: 'var(--font-mono)',
              fontWeight: '800',
              fontSize: '0.78rem',
              cursor: 'pointer'
            }}
          >
            T+0 (CURRENT)
          </button>
          <button
            onClick={() => setTimeStep(3)}
            style={{
              background: timeStep === 3 ? '#0284c7' : '#ffffff',
              color: timeStep === 3 ? '#ffffff' : '#475569',
              border: '1.5px solid #cbd5e1',
              padding: '0.45rem 1rem',
              borderRadius: '6px',
              fontFamily: 'var(--font-mono)',
              fontWeight: '800',
              fontSize: '0.78rem',
              cursor: 'pointer'
            }}
          >
            T+3 HOURS
          </button>
          <button
            onClick={() => setTimeStep(6)}
            style={{
              background: timeStep === 6 ? '#0284c7' : '#ffffff',
              color: timeStep === 6 ? '#ffffff' : '#475569',
              border: '1.5px solid #cbd5e1',
              padding: '0.45rem 1rem',
              borderRadius: '6px',
              fontFamily: 'var(--font-mono)',
              fontWeight: '800',
              fontSize: '0.78rem',
              cursor: 'pointer'
            }}
          >
            T+6 HOURS
          </button>
        </div>
      </div>

      {/* Metrics Row */}
      {simData && (
        <>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: '1rem', marginBottom: '1.25rem' }}>
            <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
              <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>HYDRO ELEVATION RISE</div>
              <div style={{ fontSize: '1.4rem', fontWeight: '800', color: timeStep > 0 ? '#dc2626' : '#0284c7', marginTop: '0.2rem' }}>
                +{simData.water_rise_meters}m Gauge
              </div>
            </div>

            <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
              <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>ESTIMATED AT-RISK POPULATION</div>
              <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#d97706', marginTop: '0.2rem' }}>
                {simData.total_impacted_population?.toLocaleString()} Persons
              </div>
            </div>

            <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
              <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>INUNDATION RADIUS</div>
              <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#0f172a', marginTop: '0.2rem' }}>
                {simData.inundation_radius_km} km²
              </div>
            </div>

            <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
              <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>ELEVATION DATA SOURCE</div>
              <div style={{ fontSize: '0.85rem', fontWeight: '800', color: '#16a34a', marginTop: '0.4rem' }}>
                Bhuvan / SRTM 30m DEM
              </div>
            </div>
          </div>

          {/* Affected Hamlets Table */}
          <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', marginBottom: '1.25rem' }}>
            <h4 style={{ fontSize: '0.85rem', color: '#0f172a', fontFamily: 'var(--font-mono)', marginBottom: '0.6rem', fontWeight: '800' }}>
              AFFECTED HAMLETS & POPULATION (PROJECTION {simData.time_step}):
            </h4>

            <div style={{ display: 'flex', gap: '0.6rem', flexWrap: 'wrap' }}>
              {simData.affected_villages?.map((v, i) => (
                <div
                  key={i}
                  style={{
                    background: '#fee2e2',
                    border: '1px solid #fecaca',
                    padding: '0.5rem 0.8rem',
                    borderRadius: '4px',
                    fontSize: '0.78rem',
                    color: '#dc2626',
                    fontWeight: '600'
                  }}
                >
                  <strong>{v.name}</strong> · Pop: {v.pop?.toLocaleString()}
                </div>
              ))}
            </div>
          </div>

          {/* Operational Triggers */}
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '1rem', background: '#f8fafc', padding: '1rem', borderRadius: '6px', border: '1.5px solid #cbd5e1' }}>
            <div>
              <strong style={{ fontSize: '0.85rem', color: '#0f172a' }}>
                Command Action Recommendation:
              </strong>
              <p style={{ fontSize: '0.78rem', color: '#475569', marginTop: '0.2rem' }}>
                {simData.recommended_action}
              </p>
            </div>

            <div style={{ display: 'flex', gap: '0.6rem' }}>
              <button
                onClick={() => {
                  setIssuedAdvisory(true);
                  setTimeout(() => setIssuedAdvisory(false), 3000);
                }}
                style={{
                  background: issuedAdvisory ? '#10b981' : '#dc2626',
                  color: '#ffffff',
                  border: 'none',
                  padding: '0.55rem 1.1rem',
                  borderRadius: '6px',
                  fontSize: '0.78rem',
                  fontWeight: '800',
                  cursor: 'pointer'
                }}
              >
                {issuedAdvisory ? '✓ ADVISORY DISPATCHED' : 'ISSUE EVACUATION NOTICE'}
              </button>
            </div>
          </div>
        </>
      )}
    </div>
  );
};
