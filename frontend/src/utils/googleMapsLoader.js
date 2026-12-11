/**
 * Shared Google Maps Platform JavaScript API Script Loader Singleton
 */
export const GOOGLE_MAPS_API_KEY =
  import.meta.env.VITE_GOOGLE_MAPS_API_KEY || '';

let googleMapsPromise = null;

export const loadGoogleMaps = (apiKey = GOOGLE_MAPS_API_KEY) => {
  if (typeof window !== 'undefined' && window.google && window.google.maps) {
    return Promise.resolve(window.google.maps);
  }

  if (googleMapsPromise) {
    return googleMapsPromise;
  }

  googleMapsPromise = new Promise((resolve, reject) => {
    if (typeof document === 'undefined') {
      reject(new Error('Window / document not defined'));
      return;
    }

    if (window.google && window.google.maps) {
      resolve(window.google.maps);
      return;
    }

    const callbackName = '__googleMapsInitCallback';
    window[callbackName] = () => {
      delete window[callbackName];
      if (window.google && window.google.maps) {
        resolve(window.google.maps);
      } else {
        reject(new Error('Google Maps loaded but window.google.maps is undefined'));
      }
    };

    const existingScript = document.getElementById('google-maps-platform-script');
    if (existingScript) {
      if (window.google && window.google.maps) {
        resolve(window.google.maps);
      } else {
        existingScript.addEventListener('load', () => {
          if (window.google && window.google.maps) resolve(window.google.maps);
        });
        existingScript.addEventListener('error', (err) => reject(err));
      }
      return;
    }

    const script = document.createElement('script');
    script.id = 'google-maps-platform-script';
    script.type = 'text/javascript';
    script.src = `https://maps.googleapis.com/maps/api/js?key=${apiKey}&libraries=places,marker&loading=async&callback=${callbackName}`;
    script.async = true;

    script.onerror = (err) => {
      googleMapsPromise = null;
      delete window[callbackName];
      reject(err);
    };

    document.head.appendChild(script);
  });

  return googleMapsPromise;
};
