import React from 'react';
import { Clock } from 'lucide-react';

export const Footer = ({ lastUpdated }) => {
  const formattedTime = lastUpdated
    ? new Date(lastUpdated).toLocaleTimeString([], {
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit'
      })
    : 'INITIALIZING...';

  return (
    <footer className="footer-container">
      <div className="footer-meta">
        <div className="footer-item">
          <Clock size={14} style={{ color: '#000000' }} />
          <span>LAST TELEMETRY UPDATE: <strong>{formattedTime}</strong></span>
        </div>
      </div>
    </footer>
  );
};
