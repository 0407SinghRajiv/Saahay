import React, { useState, useEffect } from 'react';
import { Waves, Clock, AlertOctagon } from 'lucide-react';
import { fetchSimulationData } from '../../../services/api';

export const CitizenSimulation = ({
  currentTaluka = 'Chiplun',
  onSimulationChange = null
}) => {
  const [timeStep, setTimeStep] = useState(0);
  const [simData, setSimData] = useState(null);

  useEffect(() => {
    const loadSim = async () => {
      try {
        const data = await fetchSimulationData(currentTaluka, timeStep);
        setSimData(data);
        if (onSimulationChange) {
          onSimulationChange({
            polygon: data.inundation_polygon || data.polygon_coords || [],
            details: data
          });
        }
      } catch (err) {
        console.error('Simulation load error:', err);
      }
    };
    loadSim();
  }, [currentTaluka, timeStep, onSimulationChange]);

  return (
    <div className="simulation-card" id="simulation">
      <div className="section-header-row">
        <div className="section-title-group">
          <h2>
            <Waves color="#0284c7" size={24} /> AI Flood Spread Simulation
          </h2>
          <p>
            Understand how water levels are projected to evolve in <strong>{currentTaluka}</strong> over the next 6 hours.
          </p>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', fontSize: '0.75rem', color: '#64748b' }}>
          <Clock size={14} /> Updated based on live rainfall & DEM elevation
        </div>
      </div>

      {/* Timeline Controls */}
      <div className="time-slider-container">
        <span style={{ fontSize: '0.82rem', fontWeight: '800', color: '#0f172a', textTransform: 'uppercase' }}>
          Simulation Timeline:
        </span>
        <div className="time-step-buttons">
          <button
            className={`time-step-btn ${timeStep === 0 ? 'active' : ''}`}
            onClick={() => setTimeStep(0)}
          >
            ⏱️ Now (T+0)
          </button>
          <button
            className={`time-step-btn ${timeStep === 3 ? 'active' : ''}`}
            onClick={() => setTimeStep(3)}
          >
            ⏳ +3 Hours Forecast
          </button>
          <button
            className={`time-step-btn ${timeStep === 6 ? 'active' : ''}`}
            onClick={() => setTimeStep(6)}
          >
            🌊 +6 Hours Forecast
          </button>
        </div>
      </div>

      {/* Impact Indicators */}
      {simData && (
        <>
          <div className="sim-impact-banner">
            <div className="sim-stat-card">
              <span className="label">Projected Water Rise</span>
              <div className="val" style={{ color: timeStep > 0 ? '#dc2626' : '#0284c7' }}>
                +{simData.water_rise_meters} meters
              </div>
            </div>

            <div className="sim-stat-card">
              <span className="label">Inundation Spread Radius</span>
              <div className="val">{simData.inundation_radius_km} km</div>
            </div>

            <div className="sim-stat-card alert-stat">
              <span className="label">At-Risk Population</span>
              <div className="val">~{simData.total_impacted_population?.toLocaleString()} citizens</div>
            </div>

            <div className="sim-stat-card">
              <span className="label">Forecast Horizon</span>
              <div className="val">{simData.time_step}</div>
            </div>
          </div>

          <div style={{ marginTop: '1.25rem', padding: '1rem', background: '#f8fafc', border: '1px solid #cbd5e1', borderRadius: '6px' }}>
            <strong style={{ fontSize: '0.85rem', color: '#0f172a', display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
              <AlertOctagon color="#dc2626" size={16} /> Recommended Resident Action:
            </strong>
            <p style={{ fontSize: '0.85rem', color: '#334155', marginTop: '0.35rem', fontWeight: '600' }}>
              {simData.recommended_action}
            </p>

            {simData.affected_villages && simData.affected_villages.length > 0 && (
              <div style={{ marginTop: '0.75rem' }}>
                <span style={{ fontSize: '0.75rem', fontWeight: '700', color: '#64748b' }}>
                  Wards & hamlets projected to experience water encroachment:
                </span>
                <div className="affected-villages-tags">
                  {simData.affected_villages.map((v, i) => (
                    <span key={i} className="village-tag">
                      ⚠️ {v.name} (Pop: {v.pop?.toLocaleString()})
                    </span>
                  ))}
                </div>
              </div>
            )}
          </div>
        </>
      )}
    </div>
  );
};
