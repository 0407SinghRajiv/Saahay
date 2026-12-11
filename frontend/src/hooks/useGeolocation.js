import { useState, useCallback } from 'react';
import { findNearestTaluka, haversineDistance } from '../utils/haversine';
import { lookupTalukaByTown } from '../utils/townMap';

export const useGeolocation = (talukas, onTalukaSelect) => {
  const [isLocating, setIsLocating] = useState(false);
  const [locationStatus, setLocationStatus] = useState('');
  const [showLocationNote, setShowLocationNote] = useState(false);
  const [noteText, setNoteText] = useState('');
  const [userLocation, setUserLocation] = useState(null);

  const detectLocation = useCallback(() => {
    if (!navigator.geolocation) {
      setShowLocationNote(true);
      setNoteText('Geolocation unsupported by browser — select your taluka manually.');
      setLocationStatus('Geolocation unavailable');
      return;
    }

    setIsLocating(true);
    setLocationStatus('Acquiring Location...');
    setShowLocationNote(false);

    navigator.geolocation.getCurrentPosition(
      async (pos) => {
        const { latitude, longitude, accuracy } = pos.coords;
        console.log(`Geolocation resolved: lat=${latitude}, lon=${longitude}, accuracy=${accuracy}m`);

        let matchedTalukaName = null;

        // 1. Try Reverse Geocoding via OpenStreetMap Nominatim API for administrative & village boundary matching
        try {
          const res = await fetch(`https://nominatim.openstreetmap.org/reverse?lat=${latitude}&lon=${longitude}&format=json`);
          if (res.ok) {
            const data = await res.json();
            const address = data.address || {};
            const addressStr = (data.display_name || '') + ' ' + JSON.stringify(address);
            
            // Check comprehensive town dictionary (e.g. Dhamandevi, Lote -> Khed)
            matchedTalukaName = lookupTalukaByTown(addressStr);

            if (!matchedTalukaName) {
              for (const t of talukas) {
                if (addressStr.toLowerCase().includes(t.name.toLowerCase())) {
                  matchedTalukaName = t.name;
                  break;
                }
              }
            }

            if (matchedTalukaName) {
              console.log(`Reverse Geocoding matched: ${matchedTalukaName}`);
            }
          }
        } catch (err) {
          console.warn('Reverse geocoding lookup error:', err);
        }

        // 2. Fallback to Haversine nearest distance calculation if reverse geocoding didn't match
        const nearestResult = findNearestTaluka(latitude, longitude, talukas);
        if (!matchedTalukaName && nearestResult && nearestResult.taluka) {
          matchedTalukaName = nearestResult.taluka.name;
        }

        // Determine exact distance to matched taluka
        let distKm = nearestResult ? nearestResult.distanceKm : null;
        const targetTalukaObj = talukas.find((t) => t.name.toLowerCase() === (matchedTalukaName || '').toLowerCase());
        if (targetTalukaObj) {
          const calculatedDist = haversineDistance(latitude, longitude, targetTalukaObj.lat, targetTalukaObj.long);
          distKm = Math.round(calculatedDist * 10) / 10;
        }

        const locationData = {
          lat: latitude,
          long: longitude,
          nearestTaluka: matchedTalukaName,
          distanceKm: distKm,
          accuracy: Math.round(accuracy)
        };

        setUserLocation(locationData);

        if (matchedTalukaName) {
          const distLabel = distKm !== null ? ` (${distKm} km away)` : '';
          setLocationStatus(`Nearest: ${matchedTalukaName}${distLabel}`);
          setShowLocationNote(false);

          // Automatically select the resolved taluka
          if (onTalukaSelect) {
            onTalukaSelect(matchedTalukaName, locationData);
          }
        } else {
          setLocationStatus('Selection Mode');
        }

        setIsLocating(false);
      },
      (err) => {
        console.warn('Geolocation error or timeout:', err);
        setIsLocating(false);
        setShowLocationNote(true);
        setNoteText('Browser location permission restricted — select your taluka directly from the dropdown.');
        setLocationStatus('Manual Selection Mode');
      },
      {
        enableHighAccuracy: true,  // Enforces true GPS / Wi-Fi hardware triangulation
        timeout: 12000,            // 12 second timeout for high precision hardware response
        maximumAge: 0              // Forces fresh hardware position sample
      }
    );
  }, [talukas, onTalukaSelect]);

  const dismissNote = () => {
    setShowLocationNote(false);
  };

  return {
    isLocating,
    locationStatus,
    showLocationNote,
    noteText,
    userLocation,
    detectLocation,
    dismissNote
  };
};

