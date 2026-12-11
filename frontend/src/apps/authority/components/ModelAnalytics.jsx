import React from 'react';
import { BarChart3, TrendingUp, CheckCircle, AlertCircle, Cpu } from 'lucide-react';
import { ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, Legend, CartesianGrid } from 'recharts';

export const ModelAnalytics = () => {
  const performanceData = [
    { metric: 'Ratnagiri', predicted: 42, actual: 39 },
    { metric: 'Chiplun', predicted: 78, actual: 72 },
    { metric: 'Khed', predicted: 65, actual: 68 },
    { metric: 'Sangameshwar', predicted: 54, actual: 50 },
    { metric: 'Guhagar', predicted: 30, actual: 28 },
    { metric: 'Dapoli', predicted: 35, actual: 32 }
  ];

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header">
        <div>
          <h2 className="auth-panel-title">
            <Cpu color="#7c3aed" size={22} />
            AI Model Performance & Retraining Analytics
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            Validation tracking comparing Random Forest & LSTM forecasts against ground rain-gauge measurements.
          </p>
        </div>

        <span style={{ fontSize: '0.72rem', fontFamily: 'var(--font-mono)', color: '#6d28d9', background: '#f5f3ff', padding: '0.25rem 0.6rem', borderRadius: '4px', border: '1px solid #ddd6fe', fontWeight: '700' }}>
          MODEL: RF-FLOOD-v2.1 + LSTM
        </span>
      </div>

      {/* KPI Stats */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))', gap: '1rem', marginBottom: '1.5rem' }}>
        <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>OVERALL ACCURACY</div>
          <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#16a34a', marginTop: '0.2rem' }}>91.4%</div>
          <span style={{ fontSize: '0.68rem', color: '#64748b' }}>Cross-validated on 10k events</span>
        </div>

        <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>PRECISION (HIGH RISK)</div>
          <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#0284c7', marginTop: '0.2rem' }}>89.2%</div>
          <span style={{ fontSize: '0.68rem', color: '#64748b' }}>F1-Score: 0.903</span>
        </div>

        <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>FALSE ALARM RATE</div>
          <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#d97706', marginTop: '0.2rem' }}>3.8%</div>
          <span style={{ fontSize: '0.68rem', color: '#64748b' }}>Down from 7.2% v1.0</span>
        </div>

        <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>PREDICTION LEAD TIME</div>
          <div style={{ fontSize: '1.4rem', fontWeight: '800', color: '#7c3aed', marginTop: '0.2rem' }}>6.2 Hours</div>
          <span style={{ fontSize: '0.68rem', color: '#64748b' }}>Window for pre-positioning</span>
        </div>
      </div>

      {/* Comparison Chart */}
      <div style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '6px', padding: '1.25rem' }}>
        <h4 style={{ fontSize: '0.85rem', color: '#0f172a', fontFamily: 'var(--font-mono)', marginBottom: '1rem', fontWeight: '800' }}>
          PREDICTED VS ACTUAL RAINFALL RUNOFF (mm) ACROSS KEY TALUKAS:
        </h4>

        <div style={{ width: '100%', height: '240px' }}>
          <ResponsiveContainer width="100%" height="100%">
            <BarChart data={performanceData} margin={{ top: 10, right: 10, left: -20, bottom: 0 }}>
              <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" />
              <XAxis dataKey="metric" stroke="#64748b" tick={{ fill: '#64748b', fontSize: 11 }} />
              <YAxis stroke="#64748b" tick={{ fill: '#64748b', fontSize: 11 }} />
              <Tooltip
                contentStyle={{ background: '#ffffff', border: '1px solid #cbd5e1', borderRadius: '6px', color: '#0f172a', fontSize: '12px', boxShadow: '0 4px 12px rgba(0,0,0,0.1)' }}
              />
              <Legend wrapperStyle={{ fontSize: '12px', paddingTop: '8px' }} />
              <Bar dataKey="predicted" name="AI Model Predicted (mm)" fill="#0284c7" radius={[4, 4, 0, 0]} />
              <Bar dataKey="actual" name="Ground Gauge Actual (mm)" fill="#10b981" radius={[4, 4, 0, 0]} />
            </BarChart>
          </ResponsiveContainer>
        </div>
      </div>
    </div>
  );
};

