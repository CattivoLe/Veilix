//
//  ContentView.swift
//  Veilix
//
//  Created by Alexander Omelchuk on 16. 5. 2026..
//

import SwiftUI

struct MainView: View {
    @State private var selectedImage: UIImage?
    @State private var encodedImage: UIImage?
    
    @State private var message: String = ""
    @State private var extractedMessage: String = ""
    
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFiles = false
    @State private var showShareSheet = false

    @State private var isLoading = false

    @FocusState private var isKeyboardFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 25) {
                Menu {
                    Button("Фото из галереи") {
                        showPhotoPicker = true
                        isKeyboardFocused = false
                    }
                    Button("Сделать снимок") {
                        showCamera = true
                        isKeyboardFocused = false
                    }
                    Button("Загрузить из файлов") {
                        showFiles = true
                        isKeyboardFocused = false
                    }
                } label: {
                    Group {
                        if let image = encodedImage ?? selectedImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(height: Constants.imageHeight)
                                .cornerRadius(Constants.cornerRadius)
                        } else {
                            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: Constants.imageHeight)
                                .overlay(Text("Выберите изображение"))
                        }
                    }
                }
                
                TextField("Введите скрытый текст", text: $message, axis: .vertical)
                    .focused($isKeyboardFocused)
                    .multilineTextAlignment(.leading)
                    .padding()
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
                
                if selectedImage != nil && !message.isEmpty {
                    Button("Внедрить текст") {
                        encodeMessage()
                        isKeyboardFocused = false
                        message = ""
                    }
                    .buttonStyle(.borderedProminent)
                }
                
                if selectedImage != nil {
                    Button("Извлечь текст") {
                        decodeMessage()
                        isKeyboardFocused = false
                    }
                    .buttonStyle(.bordered)
                }
                
                if !extractedMessage.isEmpty {
                    VStack(alignment: .leading) {
                        Text("Результат:")
                            .font(.headline)
                        
                        Text(extractedMessage)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(Constants.cornerRadius)
                    }
                }
                
                if encodedImage != nil {
                    Button("Экспортировать изображение") {
                        isKeyboardFocused = false
                        showShareSheet = true
                    }
                }
            }
            .padding()
        }
        .overlay {
            if isLoading {
                ProgressView("Обработка...")
                    .padding()
                    .background(Color(.systemBackground))
                    .cornerRadius(Constants.cornerRadius)
                    .shadow(radius: Constants.shadowRadius)
            }
        }
        .sheet(isPresented: $showPhotoPicker) {
            ImagePicker(
                image: $selectedImage,
                sourceType: .photoLibrary
            )
        }
        .sheet(isPresented: $showCamera) {
            ImagePicker(
                image: $selectedImage,
                sourceType: .camera
            )
        }
        .sheet(isPresented: $showFiles) {
            FileImagePicker(image: $selectedImage)
        }
        .sheet(isPresented: $showShareSheet) {
            if let image = encodedImage {
                ShareSheet(activityItems: [image])
            }
        }
        .onTapGesture {
            isKeyboardFocused = false
        }
    }

    // MARK: - Encode / Decode
    private func encodeMessage() {
        guard let image = selectedImage else { return }
        do {
            let result = try SteganographyService.encode(
                message: message,
                into: image
            )
            encodedImage = result
        } catch {
            extractedMessage = error.localizedDescription
        }
    }

    private func decodeMessage() {
        guard let image = encodedImage ?? selectedImage else { return }
        do {
            extractedMessage = try SteganographyService.decode(from: image)
        } catch {
            extractedMessage = error.localizedDescription
        }
    }
}

// MARK: - Preview

#Preview {
    MainView()
}
