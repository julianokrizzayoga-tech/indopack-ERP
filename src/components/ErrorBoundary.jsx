import React from "react";

export default class ErrorBoundary extends React.Component {
  constructor(props) {
    super(props);
    this.state = { hasError: false, error: null };
  }

  static getDerivedStateFromError(error) {
    return { hasError: true, error };
  }

  componentDidCatch(error, errorInfo) {
    console.error("IndoPack App ErrorBoundary caught an error:", error, errorInfo);
  }

  handleReload = () => {
    window.location.reload();
  };

  render() {
    if (this.state.hasError) {
      return (
        <div className="min-h-screen w-full flex items-center justify-center bg-slate-50 p-6 text-slate-800 font-sans">
          <div className="max-w-md w-full bg-white rounded-3xl border border-slate-200 shadow-xl p-8 text-center flex flex-col items-center">
            <div className="w-16 h-16 rounded-2xl bg-red-50 text-red-700 flex items-center justify-center font-bold text-2xl mb-4">
              !
            </div>
            <h1 className="text-2xl font-extrabold text-slate-900 mb-2">
              Terjadi Kendala Memuat Halaman
            </h1>
            <p className="text-slate-500 text-sm mb-6 leading-relaxed">
              Halaman ini mengalami kendala sementara. Anda dapat memuat ulang halaman atau kembali ke beranda.
            </p>
            <div className="flex flex-col sm:flex-row gap-3 w-full">
              <button
                onClick={this.handleReload}
                className="cursor-pointer flex-1 rounded-full bg-red-700 hover:bg-red-800 text-white font-semibold py-3 text-sm transition-colors"
              >
                Muat Ulang Halaman
              </button>
              <a
                href="/"
                className="cursor-pointer flex-1 rounded-full border border-slate-200 hover:border-red-300 hover:text-red-700 text-slate-700 font-semibold py-3 text-sm text-center transition-colors"
              >
                Ke Beranda
              </a>
            </div>
          </div>
        </div>
      );
    }

    return this.props.children;
  }
}
