//
//  MainContentView.swift
//  FitWithFriends
//
//  Created by Dan O'Connor on 11/21/20.
//

import Combine
import SwiftUI

struct MainContentView: View {
    let objectGraph: IObjectGraph

    @StateObject private var viewModel: AppStateViewModel
    @StateObject private var versionViewModel: AppVersionViewModel

    init(objectGraph: IObjectGraph) {
        self.objectGraph = objectGraph
        _viewModel = StateObject(wrappedValue: AppStateViewModel(authenticationManager: objectGraph.authenticationManager))
        _versionViewModel = StateObject(wrappedValue: AppVersionViewModel(appVersionManager: objectGraph.appVersionManager))
    }

    var body: some View {
        Group {
            if versionViewModel.alertState == .requiredUpdate {
                UpdateRequiredView()
            } else if viewModel.isLoggedIn {
                LoggedInContentView(objectGraph: objectGraph, versionViewModel: versionViewModel)
            } else {
                WelcomeView(objectGraph: objectGraph)
            }
        }
        .task {
            await objectGraph.appVersionManager.checkAppVersion()
        }
    }
}

struct MainContentView_Previews: PreviewProvider {
    static var loggedInObjectGraph: IObjectGraph {
        let authenticationManager = MockAuthenticationManager()
        authenticationManager.loginState = .loggedIn
        let loggedInObjectGraph = MockObjectGraph()
        loggedInObjectGraph.authenticationManager = authenticationManager

        return loggedInObjectGraph
    }

    static var previews: some View {
        MainContentView(objectGraph: MockObjectGraph())
        MainContentView(objectGraph: MainContentView_Previews.loggedInObjectGraph)
    }
}
